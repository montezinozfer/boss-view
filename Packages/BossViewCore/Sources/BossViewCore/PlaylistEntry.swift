import Foundation

/// A row of a playlist, resolved against the library and ready to show.
public struct PlaylistEntry: Sendable, Equatable, Identifiable {
    public enum Content: Sendable, Equatable {
        case header(String)
        case presentation(Presentation)
        /// The presentation this row pointed to is no longer in the library.
        case missing(UUID)
        case media(MediaReference)
    }

    /// Identifier of the playlist item, unique within the playlist even when
    /// the same presentation appears twice.
    public var id: UUID
    public var content: Content

    public init(id: UUID, content: Content) {
        self.id = id
        self.content = content
    }

    /// The presentation of this row, if it is one that exists.
    public var presentation: Presentation? {
        if case .presentation(let presentation) = content { presentation } else { nil }
    }
}

extension Library {
    /// The rows of `playlist`, top to bottom, with each presentation looked up.
    public func entries(of playlist: Playlist) -> [PlaylistEntry] {
        playlist.items.map { item in
            switch item.content {
            case .header(let title):
                PlaylistEntry(id: item.id, content: .header(title))
            case .presentation(let id):
                if let presentation = presentation(id) {
                    PlaylistEntry(id: item.id, content: .presentation(presentation))
                } else {
                    PlaylistEntry(id: item.id, content: .missing(id))
                }
            case .media(let media):
                PlaylistEntry(id: item.id, content: .media(media))
            }
        }
    }

    /// The first row below the item `itemID` that holds an existing presentation,
    /// skipping headers, media and missing ones. With `nil`, or an identifier that
    /// is not in the playlist, it is the first such row of the playlist.
    public func presentationEntry(after itemID: UUID?, in playlist: Playlist) -> PlaylistEntry? {
        let entries = entries(of: playlist)
        let start = itemID.flatMap { id in entries.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        return entries[start...].first { $0.presentation != nil }
    }

    /// The closest row above the item `itemID` that holds an existing presentation.
    /// With `nil`, or an identifier that is not in the playlist, there is none.
    public func presentationEntry(before itemID: UUID?, in playlist: Playlist) -> PlaylistEntry? {
        let entries = entries(of: playlist)
        guard let itemID, let index = entries.firstIndex(where: { $0.id == itemID }) else { return nil }
        return entries[..<index].last { $0.presentation != nil }
    }
}
