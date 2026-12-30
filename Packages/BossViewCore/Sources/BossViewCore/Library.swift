import Foundation

/// Everything in the library, in memory: presentations and playlists by
/// identifier, kept sorted by title and ready to search.
///
/// It is a value type that never touches disk; `LibraryStore` reads and writes the files.
public struct Library: Sendable, Equatable {
    /// Presentations sorted by title.
    public private(set) var presentations: [Presentation] = []
    /// Playlists sorted by title.
    public private(set) var playlists: [Playlist] = []

    private var presentationsByID: [UUID: Presentation] = [:]
    private var playlistsByID: [UUID: Playlist] = [:]
    /// Searchable text of each presentation, computed when it is inserted.
    private var searchIndex: [UUID: SearchEntry] = [:]

    private struct SearchEntry: Sendable, Equatable {
        var title: String
        var everything: String
    }

    public init(presentations: [Presentation] = [], playlists: [Playlist] = []) {
        for presentation in presentations {
            presentationsByID[presentation.id] = presentation
            searchIndex[presentation.id] = Self.entry(for: presentation)
        }
        for playlist in playlists {
            playlistsByID[playlist.id] = playlist
        }
        sortPresentations()
        sortPlaylists()
    }

    // MARK: Lookup

    public func presentation(_ id: UUID) -> Presentation? {
        presentationsByID[id]
    }

    public func playlist(_ id: UUID) -> Playlist? {
        playlistsByID[id]
    }

    // MARK: Changes

    /// Adds `presentation`, or replaces the one with the same identifier.
    public mutating func upsert(_ presentation: Presentation) {
        presentationsByID[presentation.id] = presentation
        searchIndex[presentation.id] = Self.entry(for: presentation)
        sortPresentations()
    }

    /// Adds `playlist`, or replaces the one with the same identifier.
    public mutating func upsert(_ playlist: Playlist) {
        playlistsByID[playlist.id] = playlist
        sortPlaylists()
    }

    /// - Returns: The presentation removed, or `nil` if there was none with that identifier.
    @discardableResult
    public mutating func removePresentation(_ id: UUID) -> Presentation? {
        guard let removed = presentationsByID.removeValue(forKey: id) else { return nil }
        searchIndex[id] = nil
        presentations.removeAll { $0.id == id }
        return removed
    }

    /// - Returns: The playlist removed, or `nil` if there was none with that identifier.
    @discardableResult
    public mutating func removePlaylist(_ id: UUID) -> Playlist? {
        guard let removed = playlistsByID.removeValue(forKey: id) else { return nil }
        playlists.removeAll { $0.id == id }
        return removed
    }

    // MARK: Search

    /// Presentations whose title, author or lyrics contain every word of `query`,
    /// ignoring case and accents. Those matching in the title come first; each
    /// group is sorted by title. An empty query returns every presentation.
    public func search(_ query: String) -> [Presentation] {
        let words = Self.normalize(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return presentations }

        var inTitle: [Presentation] = []
        var elsewhere: [Presentation] = []
        for presentation in presentations {
            guard let entry = searchIndex[presentation.id] else { continue }
            if words.allSatisfy({ entry.title.contains($0) }) {
                inTitle.append(presentation)
            } else if words.allSatisfy({ entry.everything.contains($0) }) {
                elsewhere.append(presentation)
            }
        }
        return inTitle + elsewhere
    }

    /// Lowercases `text` and removes accents, so "Señor" and "senor" compare equal.
    public static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func entry(for presentation: Presentation) -> SearchEntry {
        let title = normalize(presentation.title)
        var parts = [title]
        if let author = presentation.author {
            parts.append(normalize(author))
        }
        parts.append(contentsOf: presentation.slides.map { normalize($0.text) })
        return SearchEntry(title: title, everything: parts.joined(separator: "\n"))
    }

    // MARK: Order

    private mutating func sortPresentations() {
        presentations = presentationsByID.values.sorted {
            Self.precedes($0.title, $0.id, $1.title, $1.id)
        }
    }

    private mutating func sortPlaylists() {
        playlists = playlistsByID.values.sorted {
            Self.precedes($0.title, $0.id, $1.title, $1.id)
        }
    }

    /// Title order ignoring case and accents; the identifier breaks ties so the order is stable.
    private static func precedes(_ title: String, _ id: UUID, _ otherTitle: String, _ otherID: UUID) -> Bool {
        let a = normalize(title)
        let b = normalize(otherTitle)
        if a != b { return a < b }
        if title != otherTitle { return title < otherTitle }
        return id.uuidString < otherID.uuidString
    }
}
