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

    @Test func slideHasNoStyleOfItsOwnByDefault() {
        let slide = Slide(text: "a")
        #expect(slide.style == nil)
        #expect(slide.group == nil)
        #expect(slide.notes.isEmpty)
    }

    @Test func slideWithEveryFieldRoundTrips() throws {
        let slide = Slide(
            text: "a",
            group: "Coro",
            notes: "Repetir dos veces",
            style: TextStyle(alignment: .leading)
        )
        let data = try JSONEncoder().encode(slide)
        #expect(try JSONDecoder().decode(Slide.self, from: data) == slide)
    }

    @Test func slideOmitsEmptyOptionalFields() throws {
        let data = try JSONEncoder().encode(Slide(text: "a"))
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("group"))
        #expect(!json.contains("notes"))
        #expect(!json.contains("style"))
    }

    @Test func slideWithoutNewFieldsStillDecodes() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","text":"a"}"#
        let slide = try JSONDecoder().decode(Slide.self, from: Data(json.utf8))
        #expect(slide.text == "a")
        #expect(slide.notes.isEmpty)
        #expect(slide.style == nil)
    }
}
