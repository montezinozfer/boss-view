import Foundation
import Testing

@testable import BossViewCore

@Suite struct LiveControllerTests {
    let slides = ["uno", "dos", "tres"].map { Slide(text: $0) }
    let loop = MediaReference(url: URL(fileURLWithPath: "/tmp/loop.mov"))

    func loaded() -> LiveController {
        var live = LiveController()
        live.load(slides)
        return live
    }

    @Test func startsEmpty() {
        let live = LiveController()
        #expect(live.state == .empty)
        #expect(live.currentIndex == nil)
        #expect(live.slides.isEmpty)
    }

    @Test func loadDoesNotChangeTheOutput() {
        var live = loaded()
        live.go(1)
        live.setBackground(loop)
        let before = live.state

        live.load([Slide(text: "otra")])

        #expect(live.state == before)
        #expect(live.currentIndex == nil)
        #expect(live.slides.count == 1)
    }

    @Test func goSendsTheSlide() {
        var live = loaded()
        let result1 = live.go(1)
        #expect(result1)
        #expect(live.currentIndex == 1)
        #expect(live.state.slide == slides[1])
    }

    @Test(arguments: [-1, 3, 99])
    func goOutOfRangeIsIgnored(index: Int) {
        var live = loaded()
        live.go(0)
        let result2 = live.go(index)
        #expect(!result2)
        #expect(live.currentIndex == 0)
        #expect(live.state.slide == slides[0])
    }

    @Test func goWithNoSlidesIsIgnored() {
        var live = LiveController()
        let result3 = live.go(0)
        #expect(!result3)
        let result4 = live.next()
        #expect(!result4)
        #expect(live.state == .empty)
    }

    @Test func nextStartsAtFirstSlideAndAdvances() {
        var live = loaded()
        let result5 = live.next()
        #expect(result5)
        #expect(live.currentIndex == 0)
        let result6 = live.next()
        #expect(result6)
        #expect(live.currentIndex == 1)
        #expect(live.state.slide == slides[1])
    }

    @Test func nextOnLastSlideDoesNothing() {
        var live = loaded()
        live.go(2)
        let result7 = live.next()
        #expect(!result7)
        #expect(live.currentIndex == 2)
        #expect(live.state.slide == slides[2])
    }

    @Test func previousGoesBack() {
        var live = loaded()
        live.go(2)
        let result8 = live.previous()
        #expect(result8)
        #expect(live.currentIndex == 1)
        #expect(live.state.slide == slides[1])
    }

    @Test func previousOnFirstSlideDoesNothing() {
        var live = loaded()
        live.go(0)
        let result9 = live.previous()
        #expect(!result9)
        #expect(live.currentIndex == 0)
        #expect(live.state.slide == slides[0])
    }

    @Test func previousBeforeAnySlideDoesNothing() {
        var live = loaded()
        let result10 = live.previous()
        #expect(!result10)
        #expect(live.currentIndex == nil)
        #expect(live.state.slide == nil)
    }

    @Test func backgroundIsIndependentOfSlides() {
        var live = loaded()
        live.setBackground(loop)
        live.go(0)
        live.next()
        #expect(live.state.background == loop)

        live.setBackground(nil)
        #expect(live.state.background == nil)
        #expect(live.state.slide == slides[1])
    }

    @Test func clearSlideKeepsBackgroundAndPosition() {
        var live = loaded()
        live.setBackground(loop)
        live.go(1)

        live.clear(.slide)

        #expect(live.state.slide == nil)
        #expect(live.state.background == loop)
        #expect(live.currentIndex == 1)
        let result11 = live.next()
        #expect(result11)
        #expect(live.state.slide == slides[2])
    }

    @Test func clearBackgroundKeepsSlide() {
        var live = loaded()
        live.setBackground(loop)
        live.go(1)

        live.clear(.background)

        #expect(live.state.background == nil)
        #expect(live.state.slide == slides[1])
    }

    @Test func clearAllGoesBlack() {
        var live = loaded()
        live.setBackground(loop)
        live.go(1)

        live.clearAll()

        #expect(live.state == .empty)
        #expect(live.currentIndex == 1)
    }

    @Test func loadingAPresentationAppliesItsTheme() {
        let large = TextStyle(relativeSize: 0.12)
        let own = TextStyle(alignment: .leading)
        var live = LiveController()
        live.load(Presentation(
            title: "t",
            theme: Theme(style: large),
            slides: [Slide(text: "a"), Slide(text: "b", style: own)]
        ))
        live.go(0)
        #expect(live.state.slide?.style == large)
        live.go(1)
        #expect(live.state.slide?.style == own)
    }

    @Test func loadingAPresentationLeavesTheOutputUntouched() {
        var live = LiveController()
        live.load([Slide(text: "on air")])
        live.go(0)
        let before = live.state
        live.load(Presentation(title: "t", lyrics: "x"))
        #expect(live.state == before)
        #expect(live.slides.map(\.text) == ["x"])
    }

    // MARK: trigger

    @Test func triggerLoadsThePresentationAndSendsTheSlide() {
        let song = Presentation(title: "A", lyrics: "uno\n\ndos")
        var live = LiveController()

        let sent = live.trigger(1, of: song)

        #expect(sent)
        #expect(live.presentationID == song.id)
        #expect(live.currentIndex == 1)
        #expect(live.state.slide?.text == "dos")
        #expect(live.state.slide?.style == song.theme.style)
    }

    @Test func triggerOnTheSlideOnAirTakesItOffAndKeepsTheBackground() {
        let song = Presentation(title: "A", lyrics: "uno\n\ndos\n\ntres")
        var live = LiveController()
        live.setBackground(loop)
        live.trigger(1, of: song)

        let handled = live.trigger(1, of: song)

        #expect(handled)
        #expect(live.state.slide == nil)
        #expect(live.state.background == loop)
        #expect(live.currentIndex == 1)
        live.next()
        #expect(live.state.slide?.text == "tres")
    }

    @Test func triggerOnAnotherSlideOfTheSamePresentationDoesNotReload() {
        let song = Presentation(title: "A", lyrics: "uno\n\ndos")
        var live = LiveController()
        live.trigger(0, of: song)
        live.trigger(1, of: song)
        #expect(live.state.slide?.text == "dos")
        #expect(live.currentIndex == 1)
    }

    @Test func triggerSwitchesToAnotherPresentation() {
        let first = Presentation(title: "A", lyrics: "uno\n\ndos")
        let second = Presentation(title: "B", lyrics: "tres\n\ncuatro")
        var live = LiveController()
        live.trigger(1, of: first)

        live.trigger(0, of: second)

        #expect(live.presentationID == second.id)
        #expect(live.slides.map(\.text) == ["tres", "cuatro"])
        #expect(live.state.slide?.text == "tres")
        live.next()
        #expect(live.state.slide?.text == "cuatro")
    }

    @Test func triggerPicksUpAnEditedPresentation() {
        var song = Presentation(title: "A", lyrics: "uno\n\ndos")
        var live = LiveController()
        live.trigger(0, of: song)
        song.slides[1].text = "DOS"

        live.trigger(1, of: song)

        #expect(live.state.slide?.text == "DOS")
        #expect(live.slides.map(\.text) == ["uno", "DOS"])
    }

    @Test func triggerOutOfRangeChangesNothing() {
        let song = Presentation(title: "A", lyrics: "uno")
        var live = loaded()
        live.go(0)
        let before = live

        let sent = live.trigger(5, of: song)

        #expect(!sent)
        #expect(live == before)
    }

    @Test func loadingPlainSlidesForgetsThePresentation() {
        let song = Presentation(title: "A", lyrics: "uno")
        var live = LiveController()
        live.load(song)
        live.load(slides)
        #expect(live.presentationID == nil)
    }
}
