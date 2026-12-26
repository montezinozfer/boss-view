import Foundation

/// Where things live inside the library folder, and how files are named.
public struct LibraryLayout: Sendable, Equatable {
    public static let presentationExtension = "bvpres"
    public static let playlistExtension = "bvlist"
    public static let themeExtension = "bvtheme"

    /// Longest file name, without extension, that is generated from a title.
    public static let maximumNameLength = 80

    public var root: URL

    public init(root: URL) {
        self.root = root
    }

    public var presentations: URL { root.appendingPathComponent("Presentations", isDirectory: true) }
    public var playlists: URL { root.appendingPathComponent("Playlists", isDirectory: true) }
    public var themes: URL { root.appendingPathComponent("Themes", isDirectory: true) }
    /// Deleted documents are moved here instead of being removed.
    public var trash: URL { root.appendingPathComponent(".trash", isDirectory: true) }

    /// Every folder the library needs, to be created if missing.
    public var folders: [URL] { [presentations, playlists, themes, trash] }

    /// A file name, without extension, that is safe on disk and recognisable from `title`.
    ///
    /// Path separators, colons, control characters and line breaks become spaces;
    /// runs of whitespace collapse; leading dots are dropped so the file is not hidden
    /// and the name cannot point outside its folder.
    public static func fileName(for title: String, fallback: String = "Untitled") -> String {
        let forbidden: Set<Character> = ["/", "\\", ":"]
        let cleaned = String(title.map { character -> Character in
            if forbidden.contains(character) || character.isNewline { return " " }
            if character.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) {
                return " "
            }
            return character
        })
        var name = cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        name = String(name.drop(while: { $0 == "." || $0 == " " }))
        name = String(name.prefix(maximumNameLength))
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? fallback : name
    }

    /// `name`, or `name 2`, `name 3`… if it is taken.
    /// Names are compared ignoring case, as the default macOS file system does.
    public static func uniqueName(_ name: String, taken: some Sequence<String>) -> String {
        let used = Set(taken.map { $0.lowercased() })
        guard used.contains(name.lowercased()) else { return name }
        var number = 2
        while used.contains("\(name) \(number)".lowercased()) {
            number += 1
        }
        return "\(name) \(number)"
    }
}
