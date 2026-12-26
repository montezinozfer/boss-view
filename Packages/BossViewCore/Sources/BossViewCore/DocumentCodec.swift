import Foundation

/// Something the library keeps in a file of its own.
public protocol LibraryDocument: Codable, Sendable {
    /// Name of the document type as written in the file.
    static var kind: String { get }
}

extension Presentation: LibraryDocument {
    public static let kind = "presentation"
}

extension Playlist: LibraryDocument {
    public static let kind = "playlist"
}

extension Theme: LibraryDocument {
    public static let kind = "theme"
}

public enum DocumentCodecError: Error, Equatable {
    /// The file is not a document this app understands.
    case corrupt
    /// The file holds another type of document.
    case wrongKind(found: String, expected: String)
    /// The file was written by a later version of the app. It must not be overwritten.
    case newerVersion(found: Int, supported: Int)
}

/// Reads and writes library files.
///
/// A file is readable JSON, indented and with sorted keys so that it diffs well:
/// `{ "content": { … }, "kind": "presentation", "schemaVersion": 1 }`.
/// Dates are ISO 8601 to the second.
public enum DocumentCodec {
    /// Version of the format this build writes, and the newest it reads.
    public static let schemaVersion = 1

    private struct Header: Decodable {
        var schemaVersion: Int
        var kind: String
    }

    private struct Envelope<Content: Codable>: Codable {
        var schemaVersion: Int
        var kind: String
        var content: Content
    }

    public static func encode<Document: LibraryDocument>(_ document: Document) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let envelope = Envelope(schemaVersion: schemaVersion, kind: Document.kind, content: document)
        var data = try encoder.encode(envelope)
        data.append(0x0A)
        return data
    }

    /// - Throws: `DocumentCodecError`.
    public static func decode<Document: LibraryDocument>(
        _ type: Document.Type,
        from data: Data
    ) throws -> Document {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let header = try? decoder.decode(Header.self, from: data) else {
            throw DocumentCodecError.corrupt
        }
        // Checked before the content: a newer file may not even decode.
        guard header.schemaVersion <= schemaVersion else {
            throw DocumentCodecError.newerVersion(found: header.schemaVersion, supported: schemaVersion)
        }
        guard header.schemaVersion >= 1 else {
            throw DocumentCodecError.corrupt
        }
        guard header.kind == Document.kind else {
            throw DocumentCodecError.wrongKind(found: header.kind, expected: Document.kind)
        }
        guard let envelope = try? decoder.decode(Envelope<Document>.self, from: data) else {
            throw DocumentCodecError.corrupt
        }
        return envelope.content
    }
}
