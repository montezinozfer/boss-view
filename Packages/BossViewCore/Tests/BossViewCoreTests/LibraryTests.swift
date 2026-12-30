import Foundation
import Testing

@testable import BossViewCore

@Suite struct LibraryTests {
    let grace: Presentation = {
        var song = Presentation(title: "Sublime gracia", lyrics: "Sublime gracia del Señor\n\nQue a un infeliz salvó")
        song.author = "John Newton"
        return song
    }()
    let holy = Presentation(title: "Santo, santo, santo", lyrics: "Santo, santo, santo\n\nSeñor omnipotente")
    let great = Presentation(title: "Cuán grande es Él", lyrics: "Señor mi Dios\n\nAl contemplar los cielos")

    func library() -> Library {
        Library(presentations: [grace, holy, great], playlists: [Playlist(title: "Domingo")])
    }

    @Test func startsEmpty() {
        let library = Library()
        #expect(library.presentations.isEmpty)
        #expect(library.playlists.isEmpty)
        #expect(library.search("algo").isEmpty)
    }

    @Test func presentationsAreSortedByTitleIgnoringCaseAndAccents() {
        let library = Library(presentations: [
            Presentation(title: "zeta"),
            Presentation(title: "Ángel"),
            Presentation(title: "beta"),
            Presentation(title: "Alfa"),
        ])
        #expect(library.presentations.map(\.title) == ["Alfa", "Ángel", "beta", "zeta"])
    }

    @Test func sameTitlesKeepAStableOrder() {
        let a = Presentation(title: "Igual")
        let b = Presentation(title: "Igual")
        let one = Library(presentations: [a, b]).presentations.map(\.id)
        let other = Library(presentations: [b, a]).presentations.map(\.id)
        #expect(one == other)
    }

    @Test func looksUpByIdentifier() {
        let library = library()
        #expect(library.presentation(holy.id) == holy)
        #expect(library.presentation(UUID()) == nil)
        #expect(library.playlist(library.playlists[0].id)?.title == "Domingo")
    }

    @Test func upsertAddsAndReplaces() {
        var library = library()
        var renamed = holy
        renamed.title = "A Santo"
        library.upsert(renamed)
        #expect(library.presentations.count == 3)
        #expect(library.presentations.first?.id == holy.id)
        #expect(library.presentation(holy.id)?.title == "A Santo")

        library.upsert(Presentation(title: "Nueva"))
        #expect(library.presentations.count == 4)
    }

    @Test func removeDropsItFromListsAndSearch() {
        var library = library()
        let removed = library.removePresentation(holy.id)
        #expect(removed == holy)
        #expect(library.presentation(holy.id) == nil)
        #expect(library.presentations.count == 2)
        #expect(library.search("santo").isEmpty)
        #expect(library.removePresentation(holy.id) == nil)
    }

    @Test func playlistsAreAddedReplacedAndRemoved() {
        var library = Library()
        var list = Playlist(title: "Domingo")
        library.upsert(list)
        library.upsert(Playlist(title: "Boda"))
        #expect(library.playlists.map(\.title) == ["Boda", "Domingo"])

        list.title = "Aniversario"
        library.upsert(list)
        #expect(library.playlists.map(\.title) == ["Aniversario", "Boda"])

        #expect(library.removePlaylist(list.id)?.id == list.id)
        #expect(library.playlists.count == 1)
        #expect(library.removePlaylist(list.id) == nil)
    }

    // MARK: Search

    @Test func emptyQueryReturnsEverything() {
        #expect(library().search("").count == 3)
        #expect(library().search("   ").count == 3)
    }

    @Test func searchIgnoresCaseAndAccents() {
        let library = library()
        #expect(library.search("SUBLIME").map(\.id) == [grace.id])
        #expect(library.search("cuan").map(\.id) == [great.id])
        #expect(library.search("senor").count == 3)
        #expect(library.search("Señor").count == 3)
    }

    @Test func searchLooksAtLyricsAndAuthor() {
        let library = library()
        #expect(library.search("omnipotente").map(\.id) == [holy.id])
        #expect(library.search("newton").map(\.id) == [grace.id])
    }

    @Test func everyWordMustMatch() {
        let library = library()
        #expect(library.search("señor cielos").map(\.id) == [great.id])
        #expect(library.search("señor inexistente").isEmpty)
    }

    @Test func titleMatchesComeFirst() {
        let inLyrics = Presentation(title: "Aleluya", lyrics: "Cantad con gracia")
        let inTitle = Presentation(title: "Sublime gracia", lyrics: "otra cosa")
        let library = Library(presentations: [inLyrics, inTitle])
        #expect(library.search("gracia").map(\.id) == [inTitle.id, inLyrics.id])
    }

    @Test func searchSeesAnUpdatedPresentation() {
        var library = library()
        var edited = great
        edited.slides[0].text = "Nueva letra distinta"
        library.upsert(edited)
        #expect(library.search("distinta").map(\.id) == [great.id])
        #expect(library.search("mi Dios").isEmpty)
    }
}
