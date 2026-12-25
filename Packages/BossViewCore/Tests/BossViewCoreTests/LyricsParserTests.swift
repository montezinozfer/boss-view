import Testing

@testable import BossViewCore

@Suite struct LyricsParserTests {
    func texts(_ input: String) -> [String] {
        LyricsParser.slides(from: input).map(\.text)
    }

    @Test func splitsAtBlankLines() {
        let input = "Verso uno\nlínea dos\n\nCoro\nlínea dos"
        #expect(texts(input) == ["Verso uno\nlínea dos", "Coro\nlínea dos"])
    }

    @Test func emptyInputGivesNoSlides() {
        #expect(texts("").isEmpty)
        #expect(texts("\n\n  \n\t\n").isEmpty)
    }

    @Test func singleBlockIsOneSlide() {
        #expect(texts("solo una línea") == ["solo una línea"])
    }

    @Test func severalBlankLinesCountAsOneSeparator() {
        #expect(texts("a\n\n\n\nb") == ["a", "b"])
    }

    @Test func whitespaceOnlyLinesSeparateSlides() {
        #expect(texts("a\n   \t \nb") == ["a", "b"])
    }

    @Test func hyphenLinesSeparateSlides() {
        #expect(texts("a\nb\n-\nc") == ["a\nb", "c"])
        #expect(texts("a\n  ---  \nb") == ["a", "b"])
        #expect(texts("-\na\n-\n\n-\nb\n-") == ["a", "b"])
    }

    @Test func hyphensInsideALineAreKept() {
        #expect(texts("a - b\n-c") == ["a - b\n-c"])
    }

    @Test func trimsWhitespaceAroundLinesAndBlocks() {
        #expect(texts("\n\n  a  \n\tb\t\n\n") == ["a\nb"])
    }

    @Test func acceptsWindowsAndClassicMacLineEndings() {
        #expect(texts("a\r\nb\r\n\r\nc") == ["a\nb", "c"])
        #expect(texts("a\rb\r\rc") == ["a\nb", "c"])
    }

    @Test func keepsInnerSpacesAndAccents() {
        #expect(texts("Señor,  tú eres\n¡Aleluya!") == ["Señor,  tú eres\n¡Aleluya!"])
    }

    @Test func appliesTheGivenStyle() {
        let style = TextStyle(relativeSize: 0.12, outline: nil)
        let slides = LyricsParser.slides(from: "a\n\nb", style: style)
        #expect(slides.allSatisfy { $0.style == style })
        #expect(slides[0].id != slides[1].id)
    }
}
