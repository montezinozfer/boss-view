import Foundation
import Testing

@testable import BossViewCore

@Suite struct LibraryStoreTests {
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    /// A library in a fresh temporary folder, removed when the test ends.
    private func withLibrary(_ body: (LibraryStore, LibraryLayout) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("bossview-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try await body(LibraryStore(root: root), LibraryLayout(root: root))
    }

    private func song(_ title: String, lyrics: String = "uno\n\ndos") -> Presentation {
        var presentation = Presentation(title: title, lyrics: lyrics)
        presentation.modifiedAt = date
        return presentation
    }

    private func fileNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @Test func emptyLibraryIsCreatedOnLoad() async throws {
        try await withLibrary { store, layout in
            let contents = try await store.load()
            #expect(contents == LibraryStore.Contents())
            for folder in layout.folders {
                var isDirectory: ObjCBool = false
                #expect(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory))
                #expect(isDirectory.boolValue)
            }
        }
    }

    @Test func savedDocumentsComeBack() async throws {
        try await withLibrary { store, layout in
            let first = song("Canción uno")
            let second = song("Canción dos")
            var playlist = Playlist(title: "Domingo", modifiedAt: date)
            playlist.add(.presentation(first.id))

            let url = try await store.save(first)
            try await store.save(second)
            try await store.save(playlist)
            #expect(url.lastPathComponent == "Canción uno.bvpres")

            let reopened = LibraryStore(root: layout.root)
            let contents = try await reopened.load()
            #expect(Set(contents.presentations.map(\.id)) == [first.id, second.id])
            #expect(contents.presentations.first { $0.id == first.id } == first)
            #expect(contents.playlists == [playlist])
            #expect(contents.unreadable.isEmpty)
        }
    }

    @Test func savingAgainOverwritesTheSameFile() async throws {
        try await withLibrary { store, layout in
            var presentation = song("Canción")
            try await store.save(presentation)
            presentation.slides.append(Slide(text: "tres"))
            try await store.save(presentation)

            #expect(try fileNames(in: layout.presentations) == ["Canción.bvpres"])
            let contents = try await LibraryStore(root: layout.root).load()
            #expect(contents.presentations == [presentation])
        }
    }

    @Test func changingTheTitleRenamesTheFile() async throws {
        try await withLibrary { store, layout in
            var presentation = song("Borrador")
            try await store.save(presentation)
            presentation.title = "Título final"
            let url = try await store.save(presentation)

            #expect(url.lastPathComponent == "Título final.bvpres")
            #expect(try fileNames(in: layout.presentations) == ["Título final.bvpres"])
        }
    }

    @Test func renameWorksAfterReopeningTheLibrary() async throws {
        try await withLibrary { store, layout in
            var presentation = song("Borrador")
            try await store.save(presentation)

            let reopened = LibraryStore(root: layout.root)
            _ = try await reopened.load()
            presentation.title = "Final"
            try await reopened.save(presentation)
            #expect(try fileNames(in: layout.presentations) == ["Final.bvpres"])
        }
    }

    @Test func documentsWithTheSameTitleGetSeparateFiles() async throws {
        try await withLibrary { store, layout in
            let first = song("Santo")
            let second = song("Santo", lyrics: "otra letra")
            try await store.save(first)
            try await store.save(second)
            try await store.save(first)

            #expect(try fileNames(in: layout.presentations) == ["Santo 2.bvpres", "Santo.bvpres"])
            let contents = try await LibraryStore(root: layout.root).load()
            #expect(contents.presentations.count == 2)
            #expect(contents.presentations.first { $0.id == first.id } == first)
            #expect(contents.presentations.first { $0.id == second.id } == second)
        }
    }

    @Test func unsafeTitlesStayInsideTheLibrary() async throws {
        try await withLibrary { store, layout in
            let url = try await store.save(song("../../fuera"))
            #expect(url.deletingLastPathComponent().standardizedFileURL == layout.presentations.standardizedFileURL)
            let untitled = try await store.save(song("///"))
            #expect(untitled.lastPathComponent == "Untitled.bvpres")
        }
    }

    @Test func corruptFilesAreReportedAndLeftAlone() async throws {
        try await withLibrary { store, layout in
            try await store.save(song("Buena"))
            let corrupt = layout.presentations.appendingPathComponent("Rota.bvpres")
            let garbage = Data("{ esto no es json".utf8)
            try garbage.write(to: corrupt)

            let reopened = LibraryStore(root: layout.root)
            let contents = try await reopened.load()
            #expect(contents.presentations.map(\.title) == ["Buena"])
            #expect(contents.unreadable.map(\.url.lastPathComponent) == ["Rota.bvpres"])
            #expect(contents.unreadable.map(\.reason) == [.corrupt])

            // A new document with the same title must not take the corrupt file's place.
            let url = try await reopened.save(song("Rota"))
            #expect(url.lastPathComponent == "Rota 2.bvpres")
            #expect(try Data(contentsOf: corrupt) == garbage)
        }
    }

    @Test func newerFilesAreReportedAndLeftAlone() async throws {
        try await withLibrary { store, layout in
            _ = try await store.load()
            let newer = layout.presentations.appendingPathComponent("Futura.bvpres")
            let data = Data(#"{"schemaVersion":99,"kind":"presentation","content":{}}"#.utf8)
            try data.write(to: newer)

            let contents = try await store.load()
            #expect(contents.presentations.isEmpty)
            #expect(contents.unreadable.map(\.reason) == [.newerVersion])
            try await store.save(song("Futura"))
            #expect(try Data(contentsOf: newer) == data)
        }
    }

    @Test func copiedFileWithTheSameIdentifierIsReported() async throws {
        try await withLibrary { store, layout in
            let original = try await store.save(song("Canción"))
            let copy = layout.presentations.appendingPathComponent("Canción copia.bvpres")
            try FileManager.default.copyItem(at: original, to: copy)

            let contents = try await LibraryStore(root: layout.root).load()
            #expect(contents.presentations.count == 1)
            #expect(contents.unreadable.map(\.reason) == [.duplicate])
            // Files load in name order; the first one keeps the identifier.
            #expect(contents.unreadable.map(\.url.lastPathComponent) == ["Canción.bvpres"])
        }
    }

    @Test func otherFilesInTheFolderAreIgnored() async throws {
        try await withLibrary { store, layout in
            _ = try await store.load()
            try Data("x".utf8).write(to: layout.presentations.appendingPathComponent("notas.txt"))
            try Data("x".utf8).write(to: layout.presentations.appendingPathComponent(".DS_Store"))
            let contents = try await store.load()
            #expect(contents == LibraryStore.Contents())
        }
    }

    @Test func deletingMovesTheFileToTheTrash() async throws {
        try await withLibrary { store, layout in
            let presentation = song("Canción")
            try await store.save(presentation)
            let trashed = try await store.delete(presentation.id)

            #expect(try fileNames(in: layout.presentations).isEmpty)
            #expect(try fileNames(in: layout.trash) == ["Canción.bvpres"])
            let data = try Data(contentsOf: try #require(trashed))
            #expect(try DocumentCodec.decode(Presentation.self, from: data) == presentation)
            let contents = try await LibraryStore(root: layout.root).load()
            #expect(contents.presentations.isEmpty)
        }
    }

    @Test func deletingTwoDocumentsWithTheSameNameKeepsBoth() async throws {
        try await withLibrary { store, layout in
            let first = song("Canción")
            try await store.save(first)
            try await store.delete(first.id)
            let second = song("Canción")
            try await store.save(second)
            try await store.delete(second.id)
            #expect(try fileNames(in: layout.trash) == ["Canción 2.bvpres", "Canción.bvpres"])
        }
    }

    @Test func deletingAnUnknownDocumentDoesNothing() async throws {
        try await withLibrary { store, _ in
            let trashed = try await store.delete(UUID())
            #expect(trashed == nil)
        }
    }

    @Test func noTemporaryFilesAreLeftBehind() async throws {
        try await withLibrary { store, layout in
            var presentation = song("Canción")
            for index in 0..<5 {
                presentation.slides.append(Slide(text: "\(index)"))
                try await store.save(presentation)
            }
            #expect(try fileNames(in: layout.presentations) == ["Canción.bvpres"])
        }
    }
}
