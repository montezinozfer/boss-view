import Foundation
import Testing

@testable import BossViewCore

@Suite struct WorkspaceEditingTests {
    let a = Presentation(title: "A", lyrics: "a1\n\na2")
    let b = Presentation(title: "B", lyrics: "b1")
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// "Domingo": header, A, B, A. "Boda": A.
    func fixture() -> (Workspace, Playlist, Playlist) {
        var sunday = Playlist(title: "Domingo")
        sunday.add(.header("Alabanza"))
        sunday.add(.presentation(a.id))
        sunday.add(.presentation(b.id))
        sunday.add(.presentation(a.id))
        var wedding = Playlist(title: "Boda")
        wedding.add(.presentation(a.id))
        let library = Library(presentations: [a, b], playlists: [sunday, wedding])
        return (Workspace(library: library, playlistID: sunday.id), sunday, wedding)
    }

    // MARK: Presentations

    @Test func createAddsChoosesAndReportsIt() {
        var (workspace, _, _) = fixture()
        let changes = workspace.createPresentation(title: "  Nueva  ", lyrics: "uno\n\ndos", now: now)

        let created = try! #require(changes.savedPresentations.first)
        #expect(changes.savedPresentations.count == 1)
        #expect(changes.savedPlaylists.isEmpty)
        #expect(changes.deleted.isEmpty)
        #expect(created.title == "Nueva")
        #expect(created.slides.map(\.text) == ["uno", "dos"])
        #expect(created.modifiedAt == now)
        #expect(workspace.library.presentation(created.id) == created)
        #expect(workspace.selection == .init(presentationID: created.id, itemID: nil))
    }

    @Test func createWithoutTitleUsesTheFirstLine() {
        var workspace = Workspace()
        let changes = workspace.createPresentation(title: " ", lyrics: "Sublime gracia\ndel Señor\n\notra", now: now)
        #expect(changes.savedPresentations.first?.title == "Sublime gracia")

        let blank = workspace.createPresentation(title: "", lyrics: "", now: now)
        #expect(blank.savedPresentations.first?.title == "")
    }

    @Test func createCanAlsoAddToThePlaylist() {
        var (workspace, sunday, _) = fixture()
        let changes = workspace.createPresentation(title: "Nueva", lyrics: "uno", addToPlaylist: true, now: now)

        let created = try! #require(changes.savedPresentations.first)
        let saved = try! #require(changes.savedPlaylists.first)
        #expect(saved.id == sunday.id)
        #expect(saved.items.count == 5)
        #expect(saved.items.last?.content == .presentation(created.id))
        #expect(saved.modifiedAt == now)
        #expect(workspace.playlist == saved)
        #expect(workspace.selection?.itemID == saved.items.last?.id)
    }

    @Test func createWithNoPlaylistStillCreates() {
        var workspace = Workspace()
        let changes = workspace.createPresentation(title: "Nueva", lyrics: "uno", addToPlaylist: true, now: now)
        #expect(changes.savedPresentations.count == 1)
        #expect(changes.savedPlaylists.isEmpty)
    }

    @Test func createDoesNotChangeTheOutput() {
        var (workspace, _, _) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(0)
        let before = workspace.live
        _ = workspace.createPresentation(title: "Nueva", lyrics: "uno", addToPlaylist: true, now: now)
        #expect(workspace.live == before)
    }

    @Test func renameChangesTheTitleOnly() {
        var (workspace, _, _) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(0)
        let before = workspace.live

        let changes = workspace.renamePresentation(a.id, to: " Otra ", now: now)

        #expect(changes.savedPresentations.map(\.title) == ["Otra"])
        #expect(changes.savedPresentations.first?.modifiedAt == now)
        #expect(workspace.library.presentation(a.id)?.title == "Otra")
        #expect(workspace.library.presentation(a.id)?.slides == a.slides)
        #expect(workspace.live == before)
    }

    @Test func renameToTheSameTitleOrOfAnUnknownOneDoesNothing() {
        var (workspace, _, _) = fixture()
        #expect(workspace.renamePresentation(a.id, to: "A", now: now).isEmpty)
        #expect(workspace.renamePresentation(UUID(), to: "X", now: now).isEmpty)
    }

    @Test func deleteRemovesItFromTheLibraryAndEveryPlaylist() {
        var (workspace, sunday, wedding) = fixture()
        workspace.selectPlaylistItem(sunday.items[1].id)

        let changes = workspace.deletePresentation(a.id, now: now)

        #expect(changes.deleted == [a.id])
        #expect(changes.savedPresentations.isEmpty)
        #expect(Set(changes.savedPlaylists.map(\.id)) == [sunday.id, wedding.id])
        #expect(workspace.library.presentation(a.id) == nil)
        #expect(workspace.selection == nil)
        #expect(workspace.playlistEntries.map(\.content) == [.header("Alabanza"), .presentation(b)])
        #expect(workspace.library.playlist(wedding.id)?.items.isEmpty == true)
    }

    @Test func deletingWhatIsOnAirLeavesItOnAir() {
        var (workspace, _, _) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(0)
        let before = workspace.live

        _ = workspace.deletePresentation(a.id, now: now)

        #expect(workspace.live == before)
        #expect(workspace.live.state.slide?.text == "a1")
        // With nothing chosen, the arrows keep moving through what is loaded.
        let advanced = workspace.next()
        #expect(advanced)
        #expect(workspace.live.state.slide?.text == "a2")
    }

    @Test func deletingAnotherOneKeepsTheSelection() {
        var (workspace, sunday, _) = fixture()
        workspace.selectPlaylistItem(sunday.items[2].id)
        _ = workspace.deletePresentation(a.id, now: now)
        #expect(workspace.selection == .init(presentationID: b.id, itemID: sunday.items[2].id))
        #expect(workspace.deletePresentation(UUID(), now: now).isEmpty)
    }

    // MARK: Playlists

    @Test func createPlaylistOpensIt() {
        var (workspace, sunday, _) = fixture()
        workspace.selectPlaylistItem(sunday.items[1].id)

        let changes = workspace.createPlaylist(title: " Miércoles ", now: now)

        let created = try! #require(changes.savedPlaylists.first)
        #expect(created.title == "Miércoles")
        #expect(created.items.isEmpty)
        #expect(workspace.playlistID == created.id)
        #expect(workspace.library.playlists.count == 3)
        #expect(workspace.selection == .init(presentationID: a.id, itemID: nil))
    }

    @Test func ensurePlaylistCreatesOneOnlyWhenThereIsNone() {
        var empty = Workspace()
        let created = empty.ensurePlaylist(title: "Servicio", now: now)
        #expect(created.savedPlaylists.map(\.title) == ["Servicio"])
        #expect(empty.playlist?.title == "Servicio")
        #expect(empty.ensurePlaylist(title: "Servicio", now: now).isEmpty)
        #expect(empty.library.playlists.count == 1)

        var (workspace, _, _) = fixture()
        #expect(workspace.ensurePlaylist(title: "Servicio", now: now).isEmpty)
        #expect(workspace.library.playlists.count == 2)
    }

    @Test func renamePlaylist() {
        var (workspace, sunday, _) = fixture()
        let changes = workspace.renamePlaylist(sunday.id, to: "Domingo AM", now: now)
        #expect(changes.savedPlaylists.map(\.title) == ["Domingo AM"])
        #expect(workspace.playlist?.title == "Domingo AM")
        #expect(workspace.playlist?.items == sunday.items)
        #expect(workspace.renamePlaylist(sunday.id, to: "Domingo AM", now: now).isEmpty)
        #expect(workspace.renamePlaylist(UUID(), to: "X", now: now).isEmpty)
    }

    @Test func deletingThePlaylistInUseOpensAnother() {
        var (workspace, sunday, wedding) = fixture()
        workspace.selectPlaylistItem(sunday.items[1].id)

        let changes = workspace.deletePlaylist(sunday.id)

        #expect(changes.deleted == [sunday.id])
        #expect(workspace.playlistID == wedding.id)
        #expect(workspace.selection == .init(presentationID: a.id, itemID: nil))
        #expect(workspace.library.presentations.count == 2)

        _ = workspace.deletePlaylist(wedding.id)
        #expect(workspace.playlistID == nil)
        #expect(workspace.playlistEntries.isEmpty)
        #expect(workspace.deletePlaylist(wedding.id).isEmpty)
    }

    @Test func deletingAnotherPlaylistKeepsTheOneInUse() {
        var (workspace, sunday, wedding) = fixture()
        workspace.selectPlaylistItem(sunday.items[1].id)
        _ = workspace.deletePlaylist(wedding.id)
        #expect(workspace.playlistID == sunday.id)
        #expect(workspace.selection?.itemID == sunday.items[1].id)
    }

    // MARK: Rows

    @Test func addToPlaylistAppendsOrInserts() {
        var (workspace, sunday, _) = fixture()
        let appended = workspace.addToPlaylist(b.id, now: now)
        #expect(appended.savedPlaylists.first?.items.count == 5)
        #expect(appended.savedPlaylists.first?.items.last?.content == .presentation(b.id))
        #expect(appended.savedPlaylists.first?.modifiedAt == now)

        let inserted = workspace.addToPlaylist(b.id, at: 0, now: now)
        #expect(inserted.savedPlaylists.first?.items.first?.content == .presentation(b.id))
        #expect(workspace.playlist?.items.count == 6)
        #expect(workspace.playlist?.id == sunday.id)
    }

    @Test func addToPlaylistNeedsAPlaylistAndAnExistingPresentation() {
        var (workspace, _, _) = fixture()
        #expect(workspace.addToPlaylist(UUID(), now: now).isEmpty)
        var empty = Workspace(library: Library(presentations: [a]))
        #expect(empty.addToPlaylist(a.id, now: now).isEmpty)
        #expect(empty.addHeader("X", now: now).isEmpty)
    }

    @Test func headersAreAddedAndRenamed() {
        var (workspace, sunday, _) = fixture()
        let added = workspace.addHeader(" Ofrenda ", now: now)
        let header = try! #require(added.savedPlaylists.first?.items.last)
        #expect(header.content == .header("Ofrenda"))

        let renamed = workspace.renameHeader(header.id, to: "Mensaje", now: now)
        #expect(renamed.savedPlaylists.first?.items.last?.content == .header("Mensaje"))
        #expect(workspace.renameHeader(header.id, to: "Mensaje", now: now).isEmpty)
        // A row that is not a header is left alone.
        #expect(workspace.renameHeader(sunday.items[1].id, to: "X", now: now).isEmpty)
        #expect(workspace.renameHeader(UUID(), to: "X", now: now).isEmpty)
    }

    @Test func movingRowsDown() {
        var (workspace, sunday, _) = fixture()
        // header, A, B, A2 -> drag "header" to just before A2.
        let changes = workspace.movePlaylistItems(fromOffsets: [0], toOffset: 3, now: now)
        let ids = sunday.items.map(\.id)
        #expect(changes.savedPlaylists.first?.items.map(\.id) == [ids[1], ids[2], ids[0], ids[3]])
        #expect(workspace.playlist?.items.map(\.id) == [ids[1], ids[2], ids[0], ids[3]])
    }

    @Test func movingRowsUpAndToTheEnd() {
        var (workspace, sunday, _) = fixture()
        let ids = sunday.items.map(\.id)
        _ = workspace.movePlaylistItems(fromOffsets: [3], toOffset: 0, now: now)
        #expect(workspace.playlist?.items.map(\.id) == [ids[3], ids[0], ids[1], ids[2]])
        _ = workspace.movePlaylistItems(fromOffsets: [0], toOffset: 4, now: now)
        #expect(workspace.playlist?.items.map(\.id) == ids)
    }

    @Test func movingSeveralRowsKeepsTheirOrder() {
        var (workspace, sunday, _) = fixture()
        let ids = sunday.items.map(\.id)
        _ = workspace.movePlaylistItems(fromOffsets: [0, 2], toOffset: 4, now: now)
        #expect(workspace.playlist?.items.map(\.id) == [ids[1], ids[3], ids[0], ids[2]])
    }

    @Test func aMoveThatChangesNothingSavesNothing() {
        var (workspace, sunday, _) = fixture()
        #expect(workspace.movePlaylistItems(fromOffsets: [1], toOffset: 1, now: now).isEmpty)
        #expect(workspace.movePlaylistItems(fromOffsets: [1], toOffset: 2, now: now).isEmpty)
        #expect(workspace.movePlaylistItems(fromOffsets: [], toOffset: 2, now: now).isEmpty)
        #expect(workspace.movePlaylistItems(fromOffsets: [9], toOffset: 0, now: now).isEmpty)
        #expect(workspace.playlist == sunday)
    }

    @Test func aMoveOutOfRangeIsClamped() {
        var (workspace, sunday, _) = fixture()
        let ids = sunday.items.map(\.id)
        _ = workspace.movePlaylistItems(fromOffsets: [0], toOffset: 99, now: now)
        #expect(workspace.playlist?.items.map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
    }

    @Test func movingKeepsTheChosenRow() {
        var (workspace, sunday, _) = fixture()
        workspace.selectPlaylistItem(sunday.items[3].id)
        _ = workspace.movePlaylistItems(fromOffsets: [3], toOffset: 0, now: now)
        #expect(workspace.selection?.itemID == sunday.items[3].id)
        let moved = workspace.selectNextPresentation()
        #expect(moved)
        #expect(workspace.selection?.itemID == sunday.items[1].id)
    }

    @Test func removingARowKeepsThePresentation() {
        var (workspace, sunday, _) = fixture()
        workspace.selectPlaylistItem(sunday.items[1].id)

        let changes = workspace.removePlaylistItem(sunday.items[1].id, now: now)

        #expect(changes.savedPlaylists.first?.items.count == 3)
        #expect(changes.deleted.isEmpty)
        #expect(workspace.library.presentation(a.id) != nil)
        #expect(workspace.selection == .init(presentationID: a.id, itemID: nil))
        #expect(workspace.removePlaylistItem(UUID(), now: now).isEmpty)
    }

    @Test func editsNeverChangeTheOutput() {
        var (workspace, sunday, wedding) = fixture()
        workspace.selectPlaylistItem(sunday.items[1].id)
        workspace.trigger(1)
        let before = workspace.live

        _ = workspace.addToPlaylist(b.id, now: now)
        _ = workspace.addHeader("X", now: now)
        _ = workspace.movePlaylistItems(fromOffsets: [0], toOffset: 3, now: now)
        _ = workspace.removePlaylistItem(sunday.items[1].id, now: now)
        _ = workspace.renamePlaylist(sunday.id, to: "Y", now: now)
        _ = workspace.createPlaylist(title: "Z", now: now)
        _ = workspace.deletePlaylist(wedding.id)
        _ = workspace.deletePlaylist(sunday.id)

        #expect(workspace.live == before)
    }
}
