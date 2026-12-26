import Foundation

/// One entry of a playlist.
///
/// In a file it reads `{ "id": …, "type": "header", "title": … }`,
/// `{ …, "type": "presentation", "presentation": <id> }` or
/// `{ …, "type": "media", "media": { "url": … } }`.
public struct PlaylistItem: Codable, Sendable, Equatable, Identifiable {
    public enum Content: Sendable, Equatable {
        /// A title that separates sections of the service.
        case header(String)
        /// A presentation of the library, by its identifier.
        case presentation(UUID)
        case media(MediaReference)
    }

    public var id: UUID
    public var content: Content

    public init(id: UUID = UUID(), content: Content) {
        self.id = id
        self.content = content
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, title, presentation, media
    }

    private enum Kind: String, Codable {
        case header, presentation, media
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        switch try container.decode(Kind.self, forKey: .type) {
        case .header:
            content = .header(try container.decode(String.self, forKey: .title))
        case .presentation:
            content = .presentation(try container.decode(UUID.self, forKey: .presentation))
        case .media:
            content = .media(try container.decode(MediaReference.self, forKey: .media))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        switch content {
        case .header(let title):
            try container.encode(Kind.header, forKey: .type)
            try container.encode(title, forKey: .title)
        case .presentation(let presentation):
            try container.encode(Kind.presentation, forKey: .type)
            try container.encode(presentation, forKey: .presentation)
        case .media(let media):
            try container.encode(Kind.media, forKey: .type)
            try container.encode(media, forKey: .media)
        }
    }
}

/// The order of a service: headers, presentations and media, top to bottom.
public struct Playlist: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var title: String
    public var items: [PlaylistItem]
    public var modifiedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        items: [PlaylistItem] = [],
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.items = items
        self.modifiedAt = modifiedAt
    }

    /// Identifiers of the presentations in the playlist, in order, repeats included.
    public var presentationIDs: [UUID] {
        items.compactMap { item in
            if case .presentation(let id) = item.content { id } else { nil }
        }
    }

    /// Adds an item at `index`, or at the end. An index out of range is clamped.
    /// - Returns: The item added.
    @discardableResult
    public mutating func add(_ content: PlaylistItem.Content, at index: Int? = nil) -> PlaylistItem {
        let item = PlaylistItem(content: content)
        let position = min(max(index ?? items.count, 0), items.count)
        items.insert(item, at: position)
        return item
    }

    /// Moves the item with `id` so that it ends up at `index` of the resulting list.
    /// An index out of range is clamped.
    /// - Returns: `false` if no item has that identifier; the playlist is unchanged.
    @discardableResult
    public mutating func move(_ id: UUID, to index: Int) -> Bool {
        guard let current = items.firstIndex(where: { $0.id == id }) else { return false }
        let item = items.remove(at: current)
        items.insert(item, at: min(max(index, 0), items.count))
        return true
    }

    /// Removes the item with `id`.
    /// - Returns: `false` if no item has that identifier.
    @discardableResult
    public mutating func remove(_ id: UUID) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }
        items.remove(at: index)
        return true
    }
}
