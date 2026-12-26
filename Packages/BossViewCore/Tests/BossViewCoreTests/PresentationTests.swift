import Foundation
import Testing

@testable import BossViewCore

@Suite struct PresentationTests {
    private let large = TextStyle(relativeSize: 0.12)
    private let leading = TextStyle(alignment: .leading)

    @Test func lyricsBecomeSlidesWithoutOwnStyle() {
        let presentation = Presentation(title: "Canción", lyrics: "uno\n\ndos\n-\ntres")
        #expect(presentation.title == "Canción")
        #expect(presentation.slides.map(\.text) == ["uno", "dos", "tres"])
        #expect(presentation.slides.allSatisfy { $0.style == nil })
    }

    @Test func resolvedSlidesTakeTheThemeStyle() {
        let presentation = Presentation(
            title: "t",
            theme: Theme(style: large),
            slides: [Slide(text: "a"), Slide(text: "b")]
        )
        #expect(presentation.resolvedSlides.allSatisfy { $0.style == large })
    }

    @Test func ownStyleWinsOverTheTheme() {
        let presentation = Presentation(
            title: "t",
            theme: Theme(style: large),
            slides: [Slide(text: "a", style: leading), Slide(text: "b")]
        )
        #expect(presentation.resolvedSlides.map(\.style) == [leading, large])
    }

    @Test func resolvingKeepsIdentityAndContent() {
        let slide = Slide(text: "a", group: "Coro", notes: "n")
        let resolved = Presentation(title: "t", slides: [slide]).resolvedSlides[0]
        #expect(resolved.id == slide.id)
        #expect(resolved.text == "a")
        #expect(resolved.group == "Coro")
        #expect(resolved.notes == "n")
    }

    @Test func changingTheThemeChangesUnstyledSlidesOnly() {
        var presentation = Presentation(
            title: "t",
            slides: [Slide(text: "a", style: leading), Slide(text: "b")]
        )
        presentation.theme.style = large
        #expect(presentation.resolvedSlides.map(\.style) == [leading, large])
    }

    @Test func presentationRoundTripsThroughJSON() throws {
        let presentation = Presentation(
            title: "Canción",
            author: "Autor",
            copyright: "Dominio público",
            theme: Theme(name: "Grande", style: large),
            slides: [Slide(text: "a", group: "Verso 1"), Slide(text: "b", style: leading)],
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let data = try JSONEncoder().encode(presentation)
        #expect(try JSONDecoder().decode(Presentation.self, from: data) == presentation)
    }

    @Test func presentationsGetUniqueIdentifiers() {
        #expect(Presentation(title: "a").id != Presentation(title: "a").id)
    }
}
