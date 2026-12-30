import Foundation

/// What an edit left to write to disk. The app hands it to the autosaver and
/// the store as is; it decides nothing.
public struct WorkspaceChanges: Sendable, Equatable {
    public var savedPresentations: [Presentation] = []
    public var savedPlaylists: [Playlist] = []
    /// Identifiers of the documents to move to the trash.
    public var deleted: [UUID] = []

    public init() {}

    public var isEmpty: Bool {
        savedPresentations.isEmpty && savedPlaylists.isEmpty && deleted.isEmpty
    }
}

extension Workspace {
    // MARK: Presentations

    /// Creates a presentation from pasted lyrics and chooses it. An empty title
    /// becomes the first line of the lyrics.
    /// - Parameter addToPlaylist: Also adds it at the end of the playlist in use.
    public mutating func createPresentation(
        title: String,
        lyrics: String,
        addToPlaylist: Bool = false,
        now: Date = Date()
    ) -> WorkspaceChanges {
        var presentation = Presentation(title: Self.clean(title), lyrics: lyrics)
        if presentation.title.isEmpty {
            presentation.title = presentation.slides.first?.text
                .split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        }
        presentation.modifiedAt = now
        library.upsert(presentation)

        var changes = WorkspaceChanges()
        changes.savedPresentations = [presentation]
        selection = Selection(presentationID: presentation.id, itemID: nil)
        if addToPlaylist, var playlist {
            let item = playlist.add(.presentation(presentation.id))
            selection?.itemID = item.id
            changes.savedPlaylists = [store(playlist, now: now)]
        }
        return changes
    }

    /// Changes the title of a presentation. What is on air is not touched.
    public mutating func renamePresentation(_ id: UUID, to title: String, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        let title = Self.clean(title)
        guard var presentation = library.presentation(id), presentation.title != title else { return changes }
        presentation.title = title
        presentation.modifiedAt = now
        library.upsert(presentation)
        changes.savedPresentations = [presentation]
        return changes
    }

    /// Removes a presentation from the library and from every playlist.
    /// If it was chosen, nothing is chosen. If it was on air, it stays on air:
    /// the output keeps its own copy of the slides.
    public mutating func deletePresentation(_ id: UUID, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        guard library.removePresentation(id) != nil else { return changes }
        changes.deleted = [id]
        if selection?.presentationID == id {
            selection = nil
        }
        for var playlist in library.playlists where playlist.presentationIDs.contains(id) {
            playlist.items.removeAll { $0.content == .presentation(id) }
            changes.savedPlaylists.append(store(playlist, now: now))
        }
        return changes
    }

    // MARK: Playlists

    /// Creates an empty playlist and opens it.
    public mutating func createPlaylist(title: String, now: Date = Date()) -> WorkspaceChanges {
        let playlist = Playlist(title: Self.clean(title), modifiedAt: now)
        library.upsert(playlist)
        playlistID = playlist.id
        selection?.itemID = nil
        var changes = WorkspaceChanges()
        changes.savedPlaylists = [playlist]
        return changes
    }

    /// Creates a playlist named `title` and opens it, only if the library has none.
    public mutating func ensurePlaylist(title: String, now: Date = Date()) -> WorkspaceChanges {
        if playlist != nil { return WorkspaceChanges() }
        if let first = library.playlists.first {
            playlistID = first.id
            return WorkspaceChanges()
        }
        return createPlaylist(title: title, now: now)
    }

    public mutating func renamePlaylist(_ id: UUID, to title: String, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        let title = Self.clean(title)
        guard var playlist = library.playlist(id), playlist.title != title else { return changes }
        playlist.title = title
        changes.savedPlaylists = [store(playlist, now: now)]
        return changes
    }

    /// Removes a playlist. If it was the one in use, the first remaining one is opened.
    /// Its presentations stay in the library.
    public mutating func deletePlaylist(_ id: UUID) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        guard library.removePlaylist(id) != nil else { return changes }
        changes.deleted = [id]
        if playlistID == id {
            playlistID = library.playlists.first?.id
            selection?.itemID = nil
        }
        return changes
    }

    // MARK: Rows of the playlist in use

    /// Adds a presentation to the playlist in use, at `index` or at the end.
    public mutating func addToPlaylist(_ presentationID: UUID, at index: Int? = nil, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        guard var playlist, library.presentation(presentationID) != nil else { return changes }
        playlist.add(.presentation(presentationID), at: index)
        changes.savedPlaylists = [store(playlist, now: now)]
        return changes
    }

    /// Adds a header to the playlist in use, at `index` or at the end.
    public mutating func addHeader(_ title: String, at index: Int? = nil, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        guard var playlist else { return changes }
        playlist.add(.header(Self.clean(title)), at: index)
        changes.savedPlaylists = [store(playlist, now: now)]
        return changes
    }

    /// Changes the text of a header row.
    public mutating func renameHeader(_ itemID: UUID, to title: String, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        let title = Self.clean(title)
        guard var playlist,
              let index = playlist.items.firstIndex(where: { $0.id == itemID }),
              case .header(let old) = playlist.items[index].content, old != title
        else { return changes }
        playlist.items[index].content = .header(title)
        changes.savedPlaylists = [store(playlist, now: now)]
        return changes
    }

    /// Moves the rows at `offsets` so they end up before the row that was at
    /// `destination`, keeping their order: what a drag in a list reports.
    public mutating func movePlaylistItems(fromOffsets offsets: IndexSet, toOffset destination: Int, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        guard var playlist else { return changes }
        let valid = offsets.filter { playlist.items.indices.contains($0) }
        guard !valid.isEmpty else { return changes }
        let destination = min(max(destination, 0), playlist.items.count)

        let moved = valid.map { playlist.items[$0] }
        let before = playlist.items[..<destination].enumerated().filter { !valid.contains($0.offset) }.map(\.element)
        let after = playlist.items[destination...].enumerated()
            .filter { !valid.contains($0.offset + destination) }.map(\.element)
        let reordered = before + moved + after
        guard reordered != playlist.items else { return changes }
        playlist.items = reordered
        changes.savedPlaylists = [store(playlist, now: now)]
        return changes
    }

    /// Removes a row from the playlist in use. The presentation stays in the
    /// library and stays chosen.
    public mutating func removePlaylistItem(_ itemID: UUID, now: Date = Date()) -> WorkspaceChanges {
        var changes = WorkspaceChanges()
        guard var playlist, playlist.remove(itemID) else { return changes }
        if selection?.itemID == itemID {
            selection?.itemID = nil
        }
        changes.savedPlaylists = [store(playlist, now: now)]
        return changes
    }

    // MARK: Helpers

    /// Puts an edited playlist back in the library, stamped with `now`.
    private mutating func store(_ playlist: Playlist, now: Date) -> Playlist {
        var playlist = playlist
        playlist.modifiedAt = now
        library.upsert(playlist)
        return playlist
    }

    private static func clean(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
