import Foundation
import Testing

@testable import BossViewCore

@Suite struct ModelsTests {
    @Test func defaultStyleIsReadableOnVideo() {
        let style = TextStyle.default
        #expect(style.color == .white)
        #expect(style.outline != nil)
        #expect(style.shadow != nil)
        #expect(style.alignment == .center)
        #expect(style.relativeSize > 0 && style.relativeSize < 1)
    }

    @Test func slidesGetUniqueIdentifiers() {
        #expect(Slide(text: "a").id != Slide(text: "a").id)
    }

    @Test func outputStateRoundTripsThroughJSON() throws {
        let state = OutputState(
            background: MediaReference(url: URL(fileURLWithPath: "/tmp/loop.mov")),
            slide: Slide(text: "Línea uno\nLínea dos")
        )
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(OutputState.self, from: data)
        #expect(decoded == state)
    }

    @Test func styleWithoutOutlineOrShadowRoundTrips() throws {
        let style = TextStyle(outline: nil, shadow: nil, alignment: .leading)
        let data = try JSONEncoder().encode(style)
        #expect(try JSONDecoder().decode(TextStyle.self, from: data) == style)
    }

    @Test func emptyStateIsEmpty() {
        #expect(OutputState.empty.isEmpty)
        #expect(!OutputState(slide: Slide(text: "x")).isEmpty)
        #expect(OutputLayer.allCases == [.background, .slide])
    }
}
