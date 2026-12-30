import Foundation

/// A document kept in a file named after its title.
protocol StoredDocument: LibraryDocument {
    var id: UUID { get }
    var fileTitle: String { get }
    static var fileExtension: String { get }
    static func folder(in layout: LibraryLayout) -> URL
}

extension Presentation: StoredDocument {
    var fileTitle: String { title }
    static let fileExtension = LibraryLayout.presentationExtension
    static func folder(in layout: LibraryLayout) -> URL { layout.presentations }
}

extension Playlist: StoredDocument {
    var fileTitle: String { title }
    static let fileExtension = LibraryLayout.playlistExtension
    static func folder(in layout: LibraryLayout) -> URL { layout.playlists }
}

/// The library on disk: reads, saves, renames and deletes documents.
///
/// All file access happens on this actor, off the main thread. A file that
/// cannot be read is reported and left alone: it is never overwritten.
public actor LibraryStore {
    /// A file found in the library that could not be loaded.
    public struct UnreadableFile: Sendable, Equatable {
        public enum Reason: Sendable, Equatable {
            /// The file could not be read from disk.
            case unreadable
            /// The file is not a valid document.
            case corrupt
            /// The file was written by a later version of the app.
            case newerVersion
            /// Another file holds a document with the same identifier.
            case duplicate
        }

        public var url: URL
        public var reason: Reason
    }

    public struct Contents: Sendable, Equatable {
        public var presentations: [Presentation] = []
        public var playlists: [Playlist] = []
        public var unreadable: [UnreadableFile] = []

        public init() {}
    }

    public let layout: LibraryLayout
    /// Name used for documents whose title leaves no usable file name.
    public let untitledName: String

    private let files = FileManager()
    /// File of each loaded or saved document, by identifier.
    private var locations: [UUID: URL] = [:]

    public init(root: URL, untitledName: String = "Untitled") {
        layout = LibraryLayout(root: root)
        self.untitledName = untitledName
    }

    /// Creates the library folders that are missing.
    public func prepare() throws {
        for folder in layout.folders {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    /// Reads every document. Files that cannot be loaded are listed, not thrown.
    public func load() throws -> Contents {
        try prepare()
        locations.removeAll()
        var contents = Contents()
        contents.presentations = try loadAll(Presentation.self, unreadable: &contents.unreadable)
        contents.playlists = try loadAll(Playlist.self, unreadable: &contents.unreadable)
        return contents
    }

    /// Saves a presentation, renaming its file if the title changed.
    /// - Returns: The file it was written to.
    @discardableResult
    public func save(_ presentation: Presentation) throws -> URL {
        try write(presentation)
    }

    /// Saves a playlist, renaming its file if the title changed.
    /// - Returns: The file it was written to.
    @discardableResult
    public func save(_ playlist: Playlist) throws -> URL {
        try write(playlist)
    }

    /// Moves the file of the document with `id` to the library's trash folder.
    /// - Returns: Where the file ended up, or `nil` if the document has no file.
    @discardableResult
    public func delete(_ id: UUID) throws -> URL? {
        guard let url = locations[id] else { return nil }
        try files.createDirectory(at: layout.trash, withIntermediateDirectories: true)
        let fileExtension = url.pathExtension
        let name = LibraryLayout.uniqueName(
            url.deletingPathExtension().lastPathComponent,
            taken: try names(in: layout.trash, fileExtension: fileExtension)
        )
        let destination = layout.trash.appendingPathComponent(name).appendingPathExtension(fileExtension)
        try files.moveItem(at: url, to: destination)
        locations[id] = nil
        return destination
    }

    /// The file of the document with `id`, if it has been loaded or saved.
    public func location(of id: UUID) -> URL? {
        locations[id]
    }

    // MARK: - Private

    private func loadAll<Document: StoredDocument>(
        _ type: Document.Type,
        unreadable: inout [UnreadableFile]
    ) throws -> [Document] {
        var documents: [Document] = []
        for url in try documentFiles(in: Document.folder(in: layout), fileExtension: Document.fileExtension) {
            guard let data = try? Data(contentsOf: url) else {
                unreadable.append(UnreadableFile(url: url, reason: .unreadable))
                continue
            }
            do {
                let document = try DocumentCodec.decode(Document.self, from: data)
                if locations[document.id] != nil {
                    unreadable.append(UnreadableFile(url: url, reason: .duplicate))
                } else {
                    locations[document.id] = url
                    documents.append(document)
                }
            } catch DocumentCodecError.newerVersion {
                unreadable.append(UnreadableFile(url: url, reason: .newerVersion))
            } catch {
                unreadable.append(UnreadableFile(url: url, reason: .corrupt))
            }
        }
        return documents
    }

    private func write<Document: StoredDocument>(_ document: Document) throws -> URL {
        let folder = Document.folder(in: layout)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try DocumentCodec.encode(document)

        let wanted = LibraryLayout.fileName(for: document.fileTitle, fallback: untitledName)
        let current = locations[document.id].flatMap { files.fileExists(atPath: $0.path) ? $0 : nil }
        let currentName = current?.deletingPathExtension().lastPathComponent

        let name: String
        if let currentName, currentName.lowercased() == wanted.lowercased() {
            // Same file; also covers a title that only changed case.
            name = currentName
        } else {
            // Every other file counts as taken, readable or not: none is overwritten.
            let taken = try names(in: folder, fileExtension: Document.fileExtension)
                .filter { $0 != currentName }
            name = LibraryLayout.uniqueName(wanted, taken: taken)
        }

        let destination = folder.appendingPathComponent(name).appendingPathExtension(Document.fileExtension)
        // Atomic: written to a temporary file, then moved into place.
        try data.write(to: destination, options: .atomic)
        if let current, current != destination {
            // The new file is safely on disk; a failure here only leaves a stale copy.
            try? files.removeItem(at: current)
        }
        locations[document.id] = destination
        return destination
    }

    private func documentFiles(in folder: URL, fileExtension: String) throws -> [URL] {
        try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == fileExtension && !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func names(in folder: URL, fileExtension: String) throws -> [String] {
        try documentFiles(in: folder, fileExtension: fileExtension)
            .map { $0.deletingPathExtension().lastPathComponent }
    }
}
