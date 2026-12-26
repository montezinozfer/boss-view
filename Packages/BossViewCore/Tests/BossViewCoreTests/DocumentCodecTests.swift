import Foundation
import Testing

@testable import BossViewCore

@Suite struct DocumentCodecTests {
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    /// A file as version 1 writes it. If this stops decoding, the format changed.
    private let fixture = #"""
    {
      "content" : {
        "author" : "Autor",
        "id" : "11111111-1111-1111-1111-111111111111",
        "modifiedAt" : "2023-11-14T22:13:20Z",
        "slides" : [
          {
            "group" : "Verso 1",
            "id" : "22222222-2222-2222-2222-222222222222",
            "text" : "Línea uno\nLínea dos"
          },
          {
            "id" : "33333333-3333-3333-3333-333333333333",
            "notes" : "Repetir",
            "text" : "Coro"
          }
        ],
        "theme" : {
          "id" : "44444444-4444-4444-4444-444444444444",
          "name" : "Default",
          "style" : {
            "alignment" : "center",
            "color" : { "alpha" : 1, "blue" : 1, "green" : 1, "red" : 1 },
            "fontName" : "HelveticaNeue-Bold",
            "relativeSize" : 0.08
          }
        },
        "title" : "Canción",
        "futureField" : "ignored"
      },
      "kind" : "presentation",
      "schemaVersion" : 1
    }
    """#

    @Test func versionOneFileStillDecodes() throws {
        let presentation = try DocumentCodec.decode(Presentation.self, from: Data(fixture.utf8))
        #expect(presentation.title == "Canción")
        #expect(presentation.author == "Autor")
        #expect(presentation.modifiedAt == date)
        #expect(presentation.slides.map(\.text) == ["Línea uno\nLínea dos", "Coro"])
        #expect(presentation.slides[0].group == "Verso 1")
        #expect(presentation.slides[1].notes == "Repetir")
        #expect(presentation.theme.style.outline == nil)
        #expect(presentation.theme.style.alignment == .center)
    }

    @Test func everyDocumentTypeRoundTrips() throws {
        let presentation = Presentation(title: "Canción", lyrics: "a\n\nb", theme: Theme(name: "T"))
        var playlist = Playlist(title: "Domingo", modifiedAt: date)
        playlist.add(.header("Alabanza"))
        playlist.add(.presentation(presentation.id))
        let theme = Theme(name: "Grande", style: TextStyle(relativeSize: 0.12))

        var dated = presentation
        dated.modifiedAt = date
        #expect(try DocumentCodec.decode(Presentation.self, from: DocumentCodec.encode(dated)) == dated)
        #expect(try DocumentCodec.decode(Playlist.self, from: DocumentCodec.encode(playlist)) == playlist)
        #expect(try DocumentCodec.decode(Theme.self, from: DocumentCodec.encode(theme)) == theme)
    }

    @Test func filesAreReadableText() throws {
        let data = try DocumentCodec.encode(Presentation(title: "Canción / Coro", lyrics: "a", theme: Theme()))
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"schemaVersion\""))
        #expect(text.contains("\"kind\""))
        #expect(text.contains("Canción / Coro"))
        #expect(text.contains("\n"))
        #expect(text.hasSuffix("}\n"))
        // Sorted keys: "content" comes before "kind", which comes before "schemaVersion".
        let content = try #require(text.range(of: "\"content\""))
        let kind = try #require(text.range(of: "\"kind\""))
        let version = try #require(text.range(of: "\"schemaVersion\""))
        #expect(content.lowerBound < kind.lowerBound)
        #expect(kind.lowerBound < version.lowerBound)
    }

    @Test func encodingIsStable() throws {
        var presentation = Presentation(title: "t", lyrics: "a\n\nb")
        presentation.modifiedAt = date
        #expect(try DocumentCodec.encode(presentation) == DocumentCodec.encode(presentation))
    }

    @Test func garbageIsCorrupt() {
        for text in ["", "not json", "[]", "{}", #"{"schemaVersion":"one","kind":"presentation"}"#] {
            #expect(throws: DocumentCodecError.corrupt) {
                try DocumentCodec.decode(Presentation.self, from: Data(text.utf8))
            }
        }
    }

    @Test func validHeaderWithBrokenContentIsCorrupt() {
        let text = #"{"schemaVersion":1,"kind":"presentation","content":{"title":5}}"#
        #expect(throws: DocumentCodecError.corrupt) {
            try DocumentCodec.decode(Presentation.self, from: Data(text.utf8))
        }
    }

    @Test func newerVersionIsReportedEvenIfContentIsUnreadable() {
        let text = #"{"schemaVersion":2,"kind":"presentation","content":{"shape":"unknown"}}"#
        #expect(throws: DocumentCodecError.newerVersion(found: 2, supported: 1)) {
            try DocumentCodec.decode(Presentation.self, from: Data(text.utf8))
        }
    }

    @Test func versionBelowOneIsCorrupt() {
        let text = #"{"schemaVersion":0,"kind":"presentation","content":{}}"#
        #expect(throws: DocumentCodecError.corrupt) {
            try DocumentCodec.decode(Presentation.self, from: Data(text.utf8))
        }
    }

    @Test func wrongKindIsReported() throws {
        let data = try DocumentCodec.encode(Playlist(title: "p"))
        #expect(throws: DocumentCodecError.wrongKind(found: "playlist", expected: "presentation")) {
            try DocumentCodec.decode(Presentation.self, from: data)
        }
    }
}
