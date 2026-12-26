import Foundation
import Testing

@testable import BossViewCore

@Suite struct PlaylistTests {
    private func headers(_ playlist: Playlist) -> [String] {
        playlist.items.compactMap { item in
            if case .header(let title) = item.content { title } else { nil }
        }
    }

    private func sample() -> Playlist {
        var playlist = Playlist(title: "Domingo")
        playlist.add(.header("a"))
        playlist.add(.header("b"))
        playlist.add(.header("c"))
        return playlist
    }

    @Test func addAppendsByDefault() {
        #expect(headers(sample()) == ["a", "b", "c"])
    }

    @Test func addInsertsAtIndexAndClamps() {
        var playlist = sample()
        playlist.add(.header("first"), at: 0)
        playlist.add(.header("last"), at: 99)
        playlist.add(.header("negative"), at: -5)
        #expect(headers(playlist) == ["negative", "first", "a", "b", "c", "last"])
    }

    @Test func moveForwardAndBackward() {
        var playlist = sample()
        let a = playlist.items[0].id
        let moved = playlist.move(a, to: 2)
        #expect(moved)
        #expect(headers(playlist) == ["b", "c", "a"])
        let back = playlist.move(a, to: 0)
        #expect(back)
        #expect(headers(playlist) == ["a", "b", "c"])
    }

    @Test func moveClampsAndRejectsUnknownItems() {
        var playlist = sample()
        let a = playlist.items[0].id
        let clamped = playlist.move(a, to: 99)
        #expect(clamped)
        #expect(headers(playlist) == ["b", "c", "a"])
        let unknown = playlist.move(UUID(), to: 0)
        #expect(!unknown)
        #expect(headers(playlist) == ["b", "c", "a"])
    }

    @Test func removeDeletesOnlyThatItem() {
        var playlist = sample()
        let b = playlist.items[1].id
        let removed = playlist.remove(b)
        #expect(removed)
        #expect(headers(playlist) == ["a", "c"])
        let again = playlist.remove(b)
        #expect(!again)
    }

    @Test func samePresentationCanAppearTwice() {
        let song = UUID()
        var playlist = Playlist(title: "p")
        playlist.add(.presentation(song))
        playlist.add(.header("Mensaje"))
        playlist.add(.presentation(song))
        #expect(playlist.presentationIDs == [song, song])
        #expect(playlist.items[0].id != playlist.items[2].id)
    }

    @Test func playlistRoundTripsThroughJSON() throws {
        var playlist = Playlist(title: "Domingo", modifiedAt: Date(timeIntervalSince1970: 1_700_000_000))
        playlist.add(.header("Alabanza"))
        playlist.add(.presentation(UUID()))
        playlist.add(.media(MediaReference(url: URL(fileURLWithPath: "/tmp/loop.mov"))))
        let data = try JSONEncoder().encode(playlist)
        #expect(try JSONDecoder().decode(Playlist.self, from: data) == playlist)
    }

    @Test func itemsReadPlainlyInAFile() throws {
        let json = #"""
        {"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","type":"header","title":"Alabanza"}
        """#
        let item = try JSONDecoder().decode(PlaylistItem.self, from: Data(json.utf8))
        #expect(item.content == .header("Alabanza"))

        let encoded = String(decoding: try JSONEncoder().encode(item), as: UTF8.self)
        #expect(encoded.contains(#""type":"header""#))
        #expect(encoded.contains(#""title":"Alabanza""#))
    }

    @Test func unknownItemTypeIsRejected() {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","type":"hologram"}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(PlaylistItem.self, from: Data(json.utf8))
        }
    }
}
