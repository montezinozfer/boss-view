import Foundation

/// Everything the control window shows and operates: the library, the playlist
/// in use, the presentation chosen and what is on air.
///
/// It is a value type with no side effects. The app applies a command, sends
/// `live.state` to the output and repaints; nothing here touches disk or screen.
///
/// Choosing is not going on air: only `trigger`, `next` and `previous` change
/// the slide the audience sees.
public struct Workspace: Sendable, Equatable {
    /// The presentation whose slides are shown in the grid.
    public struct Selection: Sendable, Equatable {
        public var presentationID: UUID
        /// The playlist row it was chosen from; `nil` when chosen from the library.
        public var itemID: UUID?

        public init(presentationID: UUID, itemID: UUID? = nil) {
            self.presentationID = presentationID
            self.itemID = itemID
        }
    }

    public internal(set) var library: Library
    /// The playlist in use.
    public internal(set) var playlistID: UUID?
    public internal(set) var selection: Selection?
    public internal(set) var live = LiveController()

    /// Filters the library list.
    public var searchText = ""

    /// What `next()` does on the last slide and `previous()` on the first one.
    /// Off: they stop. On: they cross to the neighbouring presentation of the playlist.
    public var advancesAcrossPresentations = false

    /// - Parameters:
    ///   - playlistID: The playlist to open; the first one by title if it does not exist.
    ///   - selectedPresentationID: The presentation to choose, if it exists.
    public init(library: Library = Library(), playlistID: UUID? = nil, selectedPresentationID: UUID? = nil) {
        self.library = library
        self.playlistID = playlistID.flatMap { library.playlist($0)?.id } ?? library.playlists.first?.id
        if let id = selectedPresentationID, library.presentation(id) != nil {
            selection = Selection(presentationID: id, itemID: nil)
        }
    }

    // MARK: What is shown

    public var playlist: Playlist? {
        playlistID.flatMap { library.playlist($0) }
    }

    /// Rows of the playlist in use.
    public var playlistEntries: [PlaylistEntry] {
        playlist.map { library.entries(of: $0) } ?? []
    }

    /// The library list, filtered by `searchText`.
    public var libraryResults: [Presentation] {
        library.search(searchText)
    }

    public var selectedPresentation: Presentation? {
        selection.flatMap { library.presentation($0.presentationID) }
    }

    /// Slides of the chosen presentation, as they would go on air.
    public var slides: [Slide] {
        selectedPresentation?.resolvedSlides ?? []
    }

    /// The slide the audience sees, if any.
    public var onAirSlideID: UUID? {
        live.state.slide?.id
    }

    /// The presentation the slide on air belongs to, if any.
    public var onAirPresentationID: UUID? {
        live.state.slide == nil ? nil : live.presentationID
    }

    /// Slides that may be triggered next and must be drawn ahead of time:
    /// those of the chosen presentation and those of the one on air.
    public var slidesToPrepare: [Slide] {
        var result = slides
        var seen = Set(result.map(\.id))
        for slide in live.slides where seen.insert(slide.id).inserted {
            result.append(slide)
        }
        if let onAir = live.state.slide, seen.insert(onAir.id).inserted {
            result.append(onAir)
        }
        if advancesAcrossPresentations {
            // The slides an arrow key can reach in the neighbouring presentations.
            let reachable = [
                neighbour(forward: true)?.presentation.resolvedSlides.first,
                neighbour(forward: false)?.presentation.resolvedSlides.last,
            ]
            for case let slide? in reachable where seen.insert(slide.id).inserted {
                result.append(slide)
            }
        }
        return result
    }

    // MARK: Choosing (never changes the output)

    /// Opens another playlist.
    /// - Returns: `false` if it does not exist.
    @discardableResult
    public mutating func selectPlaylist(_ id: UUID) -> Bool {
        guard library.playlist(id) != nil else { return false }
        guard id != playlistID else { return true }
        playlistID = id
        // The row belonged to the playlist that was open.
        selection?.itemID = nil
        return true
    }

    /// Chooses a presentation from the library list.
    /// - Returns: `false` if it does not exist.
    @discardableResult
    public mutating func selectPresentation(_ id: UUID) -> Bool {
        guard library.presentation(id) != nil else { return false }
        selection = Selection(presentationID: id, itemID: nil)
        return true
    }

    /// Chooses the presentation of a row of the playlist in use.
    /// - Returns: `false` if the row does not exist or holds no presentation.
    @discardableResult
    public mutating func selectPlaylistItem(_ itemID: UUID) -> Bool {
        guard let entry = playlistEntries.first(where: { $0.id == itemID }),
              let presentation = entry.presentation
        else { return false }
        selection = Selection(presentationID: presentation.id, itemID: itemID)
        return true
    }

    /// Chooses the next presentation of the playlist; the first one if none is chosen.
    @discardableResult
    public mutating func selectNextPresentation() -> Bool {
        guard let playlist else { return false }
        let anchor = selectionAnchor(in: playlist)
        // A chosen presentation that is not in the playlist has no neighbours.
        if selection != nil, anchor == nil { return false }
        guard let entry = library.presentationEntry(after: anchor, in: playlist) else { return false }
        return selectPlaylistItem(entry.id)
    }

    /// Chooses the previous presentation of the playlist.
    @discardableResult
    public mutating func selectPreviousPresentation() -> Bool {
        guard let playlist, let anchor = selectionAnchor(in: playlist),
              let entry = library.presentationEntry(before: anchor, in: playlist)
        else { return false }
        return selectPlaylistItem(entry.id)
    }

    /// The playlist row the chosen presentation stands on: the one it was chosen
    /// from, or its first appearance when it was chosen from the library.
    private func selectionAnchor(in playlist: Playlist) -> UUID? {
        guard let selection else { return nil }
        if let itemID = selection.itemID, playlist.items.contains(where: { $0.id == itemID }) {
            return itemID
        }
        return playlist.items.first { $0.content == .presentation(selection.presentationID) }?.id
    }

    // MARK: Live commands

    /// A click on slide `index` of the chosen presentation: it goes on air, or
    /// comes off if it already was.
    @discardableResult
    public mutating func trigger(_ index: Int) -> Bool {
        guard let presentation = selectedPresentation else { return false }
        return live.trigger(index, of: presentation)
    }

    /// Advances one slide of the chosen presentation. If it is not the one on
    /// air, its first slide goes on air. With nothing chosen it advances what is loaded.
    @discardableResult
    public mutating func next() -> Bool {
        guard let presentation = selectedPresentation else { return live.next() }
        guard isLoaded(presentation), let current = live.currentIndex else {
            if live.go(0, of: presentation) { return true }
            // A chosen presentation with no slides is stepped over, like when crossing.
            return advancesAcrossPresentations && cross(forward: true)
        }
        if live.go(current + 1, of: presentation) { return true }
        guard advancesAcrossPresentations else { return false }
        return cross(forward: true)
    }

    /// Goes back one slide of the chosen presentation. If it is not the one on
    /// air nothing happens. With nothing chosen it goes back in what is loaded.
    @discardableResult
    public mutating func previous() -> Bool {
        guard let presentation = selectedPresentation else { return live.previous() }
        guard isLoaded(presentation), let current = live.currentIndex else { return false }
        if live.go(current - 1, of: presentation) { return true }
        guard advancesAcrossPresentations else { return false }
        return cross(forward: false)
    }

    public mutating func setBackground(_ media: MediaReference?) {
        live.setBackground(media)
    }

    public mutating func clear(_ layer: OutputLayer) {
        live.clear(layer)
    }

    public mutating func clearAll() {
        live.clearAll()
    }

    private func isLoaded(_ presentation: Presentation) -> Bool {
        live.presentationID == presentation.id
    }

    /// Moves to the neighbouring presentation of the playlist that has slides,
    /// chooses it and sends its first slide (forward) or its last one (backward).
    private mutating func cross(forward: Bool) -> Bool {
        guard let (itemID, presentation) = neighbour(forward: forward) else { return false }
        selection = Selection(presentationID: presentation.id, itemID: itemID)
        return live.go(forward ? 0 : presentation.slides.count - 1, of: presentation)
    }

    /// The closest presentation with slides below (or above) the chosen one in
    /// the playlist, with the row it stands on.
    private func neighbour(forward: Bool) -> (itemID: UUID, presentation: Presentation)? {
        guard let playlist, var anchor = selectionAnchor(in: playlist) else { return nil }
        while let entry = forward
            ? library.presentationEntry(after: anchor, in: playlist)
            : library.presentationEntry(before: anchor, in: playlist)
        {
            anchor = entry.id
            if let presentation = entry.presentation, !presentation.slides.isEmpty {
                return (entry.id, presentation)
            }
        }
        return nil
    }
}
