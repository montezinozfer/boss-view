import Foundation
import Testing

@testable import BossViewCore

@Suite struct LibraryLayoutTests {
    @Test func foldersHangFromTheRoot() {
        let layout = LibraryLayout(root: URL(fileURLWithPath: "/tmp/BossView"))
        #expect(layout.presentations.path == "/tmp/BossView/Presentations")
        #expect(layout.playlists.path == "/tmp/BossView/Playlists")
        #expect(layout.themes.path == "/tmp/BossView/Themes")
        #expect(layout.trash.path == "/tmp/BossView/.trash")
        #expect(layout.folders.count == 4)
    }

    @Test func ordinaryTitlesAreKept() {
        #expect(LibraryLayout.fileName(for: "Cuán grande es Él") == "Cuán grande es Él")
        #expect(LibraryLayout.fileName(for: "10,000 Reasons (Bless the Lord)") == "10,000 Reasons (Bless the Lord)")
        #expect(LibraryLayout.fileName(for: "聖なるかな") == "聖なるかな")
    }

    @Test func separatorsAndControlCharactersBecomeSpaces() {
        #expect(LibraryLayout.fileName(for: "Verso/Coro") == "Verso Coro")
        #expect(LibraryLayout.fileName(for: "a\\b:c") == "a b c")
        #expect(LibraryLayout.fileName(for: "línea uno\nlínea dos\ttres") == "línea uno línea dos tres")
        #expect(LibraryLayout.fileName(for: "a\u{0}b\u{7}c") == "a b c")
    }

    @Test func whitespaceIsCollapsedAndTrimmed() {
        #expect(LibraryLayout.fileName(for: "   mucho    espacio   ") == "mucho espacio")
    }

    @Test func namesAreNeverHiddenOrTraversing() {
        #expect(LibraryLayout.fileName(for: ".oculto") == "oculto")
        #expect(LibraryLayout.fileName(for: "../../etc/passwd") == "etc passwd")
        #expect(LibraryLayout.fileName(for: "..") == "Untitled")
    }

    @Test func emptyTitlesUseTheFallback() {
        #expect(LibraryLayout.fileName(for: "") == "Untitled")
        #expect(LibraryLayout.fileName(for: "  \n ") == "Untitled")
        #expect(LibraryLayout.fileName(for: "///", fallback: "Sin título") == "Sin título")
    }

    @Test func longTitlesAreCut() {
        let name = LibraryLayout.fileName(for: String(repeating: "palabra ", count: 40))
        #expect(name.count <= LibraryLayout.maximumNameLength)
        #expect(!name.hasSuffix(" "))
        #expect(name.hasPrefix("palabra palabra"))
    }

    @Test func freeNamesAreKept() {
        #expect(LibraryLayout.uniqueName("Canción", taken: ["Otra"]) == "Canción")
        #expect(LibraryLayout.uniqueName("Canción", taken: [String]()) == "Canción")
    }

    @Test func takenNamesGetANumber() {
        #expect(LibraryLayout.uniqueName("Canción", taken: ["Canción"]) == "Canción 2")
        #expect(LibraryLayout.uniqueName("Canción", taken: ["Canción", "Canción 2", "Canción 3"]) == "Canción 4")
    }

    @Test func comparisonIgnoresCase() {
        #expect(LibraryLayout.uniqueName("Canción", taken: ["CANCIÓN"]) == "Canción 2")
        #expect(LibraryLayout.uniqueName("Canción", taken: ["canción", "CANCIÓN 2"]) == "Canción 3")
    }
}
