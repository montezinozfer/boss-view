import Foundation
import Testing

@testable import BossViewCore

@Suite struct PlaylistEntryTests {
    let first = Presentation(title: "Primera", lyrics: "a")
    let second = Presentation(title: "Segunda", lyrics: "b")
    let gone = UUID()
    let clip = MediaReference(url: URL(fileURLWithPath: "/tmp/clip.mov"))

    /// header, first, missing, media, second, first (again)
    func fixture() -> (Library, Playlist) {
        var playlist = Playlist(title: "Domingo")
        playlist.add(.header("Alabanza"))
        playlist.add(.presentation(first.id))
        playlist.add(.presentation(gone))
        playlist.add(.media(clip))
        playlist.add(.presentation(second.id))
        playlist.add(.presentation(first.id))
        return (Library(presentations: [first, second], playlists: [playlist]), playlist)
    }

    @Test func entriesResolveEveryKindOfRow() {
        let (library, playlist) = fixture()
        let entries = library.entries(of: playlist)

        #expect(entries.map(\.id) == playlist.items.map(\.id))
        #expect(entries.map(\.content) == [
            .header("Alabanza"),
            .presentation(first),
            .missing(gone),
            .media(clip),
            .presentation(second),
            .presentation(first),
        ])
        #expect(entries[1].presentation == first)
        #expect(entries[0].presentation == nil)
        #expect(entries[2].presentation == nil)
    }

    @Test func anEmptyPlaylistHasNoEntries() {
        let library = Library()
        let playlist = Playlist(title: "Vacía")
        #expect(library.entries(of: playlist).isEmpty)
        #expect(library.presentationEntry(after: nil, in: playlist) == nil)
        #expect(library.presentationEntry(before: nil, in: playlist) == nil)
    }

    @Test func afterNothingIsTheFirstPresentation() {
        let (library, playlist) = fixture()
        #expect(library.presentationEntry(after: nil, in: playlist)?.id == playlist.items[1].id)
        #expect(library.presentationEntry(after: UUID(), in: playlist)?.id == playlist.items[1].id)
    }

    @Test func afterSkipsMissingAndMedia() {
        let (library, playlist) = fixture()
        let next = library.presentationEntry(after: playlist.items[1].id, in: playlist)
        #expect(next?.id == playlist.items[4].id)
        #expect(next?.presentation == second)
    }

    @Test func repeatsAreSeparateRows() {
        let (library, playlist) = fixture()
        let next = library.presentationEntry(after: playlist.items[4].id, in: playlist)
        #expect(next?.id == playlist.items[5].id)
        #expect(next?.presentation == first)
    }

    @Test func afterTheLastThereIsNone() {
        let (library, playlist) = fixture()
        #expect(library.presentationEntry(after: playlist.items[5].id, in: playlist) == nil)
    }

    @Test func beforeSkipsMissingAndMedia() {
        let (library, playlist) = fixture()
        let previous = library.presentationEntry(before: playlist.items[4].id, in: playlist)
        #expect(previous?.id == playlist.items[1].id)
    }

    @Test func beforeTheFirstThereIsNone() {
        let (library, playlist) = fixture()
        #expect(library.presentationEntry(before: playlist.items[1].id, in: playlist) == nil)
        #expect(library.presentationEntry(before: nil, in: playlist) == nil)
        #expect(library.presentationEntry(before: UUID(), in: playlist) == nil)
    }

    @Test func aHeaderCanBeTheAnchor() {
        let (library, playlist) = fixture()
        #expect(library.presentationEntry(after: playlist.items[0].id, in: playlist)?.id == playlist.items[1].id)
    }
}
