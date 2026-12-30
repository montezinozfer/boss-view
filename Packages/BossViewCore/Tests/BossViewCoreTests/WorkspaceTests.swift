import Foundation
import Testing

@testable import BossViewCore

/// `#expect` cannot wrap a mutating call, so its result is checked here.
private func yes(_ value: Bool, _ location: SourceLocation = #_sourceLocation) {
    #expect(value, sourceLocation: location)
}

private func no(_ value: Bool, _ location: SourceLocation = #_sourceLocation) {
    #expect(!value, sourceLocation: location)
}

@Suite struct WorkspaceTests {
    let a = Presentation(title: "A", lyrics: "a1\n\na2\n\na3")
    let b = Presentation(title: "B", lyrics: "b1\n\nb2")
    let c = Presentation(title: "C", lyrics: "c1")
    let empty = Presentation(title: "Vacía")
    let loop = MediaReference(url: URL(fileURLWithPath: "/tmp/loop.mov"))

    /// Playlist: header, A, empty, B, A. C is only in the library.
    func fixture() -> (Workspace, Playlist) {
        var playlist = Playlist(title: "Domingo")
        playlist.add(.header("Alabanza"))
        playlist.add(.presentation(a.id))
        playlist.add(.presentation(empty.id))
        playlist.add(.presentation(b.id))
        playlist.add(.presentation(a.id))
        let library = Library(presentations: [a, b, c, empty], playlists: [playlist])
        return (Workspace(library: library), playlist)
    }

    // MARK: Start

    @Test func startsWithTheFirstPlaylistAndNothingChosen() {
        let (workspace, playlist) = fixture()
        #expect(workspace.playlistID == playlist.id)
        #expect(workspace.selection == nil)
        #expect(workspace.slides.isEmpty)
        #expect(workspace.live.state == .empty)
        #expect(workspace.playlistEntries.count == 5)
        #expect(workspace.libraryResults.count == 4)
    }

    @Test func restoresWhatStillExists() {
        let (base, playlist) = fixture()
        let restored = Workspace(library: base.library, playlistID: playlist.id, selectedPresentationID: b.id)
        #expect(restored.selectedPresentation == b)
        #expect(restored.live.state == .empty)

        let stale = Workspace(library: base.library, playlistID: UUID(), selectedPresentationID: UUID())
        #expect(stale.playlistID == playlist.id)
        #expect(stale.selection == nil)
    }

    @Test func anEmptyLibraryWorks() {
        var workspace = Workspace()
        #expect(workspace.playlist == nil)
        #expect(workspace.playlistEntries.isEmpty)
        no(workspace.next())
        no(workspace.previous())
        no(workspace.trigger(0))
        no(workspace.selectNextPresentation())
        no(workspace.selectPreviousPresentation())
        #expect(workspace.live.state == .empty)
    }

    // MARK: Choosing

    @Test func choosingNeverChangesTheOutput() {
        var (workspace, playlist) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(1)
        workspace.setBackground(loop)
        let before = workspace.live.state

        workspace.selectPresentation(b.id)
        workspace.selectPlaylistItem(playlist.items[3].id)
        workspace.selectNextPresentation()
        workspace.selectPreviousPresentation()
        workspace.selectPlaylist(playlist.id)
        workspace.searchText = "b"

        #expect(workspace.live.state == before)
        #expect(workspace.onAirPresentationID == a.id)
    }

    @Test func choosingShowsItsSlidesWithTheThemeApplied() {
        var (workspace, _) = fixture()
        yes(workspace.selectPresentation(b.id))
        #expect(workspace.slides.map(\.text) == ["b1", "b2"])
        #expect(workspace.slides.allSatisfy { $0.style == b.theme.style })
        no(workspace.selectPresentation(UUID()))
        #expect(workspace.selectedPresentation == b)
    }

    @Test func choosingARowRemembersTheRow() {
        var (workspace, playlist) = fixture()
        yes(workspace.selectPlaylistItem(playlist.items[4].id))
        #expect(workspace.selection == .init(presentationID: a.id, itemID: playlist.items[4].id))
        no(workspace.selectPlaylistItem(playlist.items[0].id))
        no(workspace.selectPlaylistItem(UUID()))
    }

    @Test func nextPresentationWalksThePlaylist() {
        var (workspace, playlist) = fixture()
        yes(workspace.selectNextPresentation())
        #expect(workspace.selection?.itemID == playlist.items[1].id)
        yes(workspace.selectNextPresentation())
        #expect(workspace.selectedPresentation == empty)
        yes(workspace.selectNextPresentation())
        #expect(workspace.selectedPresentation == b)
        yes(workspace.selectNextPresentation())
        #expect(workspace.selection?.itemID == playlist.items[4].id)
        no(workspace.selectNextPresentation())
        #expect(workspace.selection?.itemID == playlist.items[4].id)
    }

    @Test func previousPresentationWalksBack() {
        var (workspace, playlist) = fixture()
        workspace.selectPlaylistItem(playlist.items[4].id)
        yes(workspace.selectPreviousPresentation())
        #expect(workspace.selectedPresentation == b)
        workspace.selectPlaylistItem(playlist.items[1].id)
        no(workspace.selectPreviousPresentation())
    }

    @Test func aPresentationChosenFromTheLibraryUsesItsFirstRow() {
        var (workspace, playlist) = fixture()
        workspace.selectPresentation(a.id)
        yes(workspace.selectNextPresentation())
        #expect(workspace.selection?.itemID == playlist.items[2].id)
    }

    @Test func aPresentationOutsideThePlaylistHasNoNeighbours() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(c.id)
        no(workspace.selectNextPresentation())
        no(workspace.selectPreviousPresentation())
        #expect(workspace.selectedPresentation == c)
    }

    @Test func openingAnotherPlaylistKeepsThePresentationButNotTheRow() {
        var (workspace, playlist) = fixture()
        let other = Playlist(title: "Boda")
        workspace.library.upsert(other)
        workspace.selectPlaylistItem(playlist.items[3].id)

        yes(workspace.selectPlaylist(other.id))
        #expect(workspace.playlist?.id == other.id)
        #expect(workspace.selection == .init(presentationID: b.id, itemID: nil))
        no(workspace.selectPlaylist(UUID()))
        #expect(workspace.playlistID == other.id)
    }

    @Test func searchFiltersTheLibraryList() {
        var (workspace, _) = fixture()
        workspace.searchText = "b1"
        #expect(workspace.libraryResults.map(\.id) == [b.id])
    }

    // MARK: Trigger

    @Test func triggerSendsASlideOfTheChosenPresentation() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(a.id)
        yes(workspace.trigger(1))
        #expect(workspace.live.state.slide?.text == "a2")
        #expect(workspace.onAirSlideID == workspace.slides[1].id)
        #expect(workspace.onAirPresentationID == a.id)
        no(workspace.trigger(9))
    }

    @Test func triggerAgainTakesItOff() {
        var (workspace, _) = fixture()
        workspace.setBackground(loop)
        workspace.selectPresentation(a.id)
        workspace.trigger(1)
        workspace.trigger(1)
        #expect(workspace.live.state.slide == nil)
        #expect(workspace.live.state.background == loop)
        #expect(workspace.onAirSlideID == nil)
        #expect(workspace.onAirPresentationID == nil)
    }

    @Test func triggerWithNothingChosenDoesNothing() {
        var (workspace, _) = fixture()
        no(workspace.trigger(0))
        #expect(workspace.live.state == .empty)
    }

    // MARK: Next and previous

    @Test func nextStartsTheChosenPresentation() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(a.id)
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "a1")
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "a2")
        yes(workspace.previous())
        #expect(workspace.live.state.slide?.text == "a1")
        no(workspace.previous())
        #expect(workspace.live.state.slide?.text == "a1")
    }

    @Test func nextOnAnotherChosenPresentationStartsIt() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(2)
        workspace.selectPresentation(b.id)

        no(workspace.previous())
        #expect(workspace.live.state.slide?.text == "a3")
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "b1")
        #expect(workspace.onAirPresentationID == b.id)
    }

    @Test func nextContinuesAfterTheSlideWasTakenOff() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(0)
        workspace.clear(.slide)
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "a2")
    }

    @Test func nextStopsOnTheLastSlideByDefault() {
        var (workspace, playlist) = fixture()
        workspace.selectPlaylistItem(playlist.items[1].id)
        workspace.trigger(2)
        let before = workspace

        no(workspace.next())
        #expect(workspace == before)
    }

    @Test func nextOnAnEmptyPresentationDoesNothing() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(empty.id)
        no(workspace.next())
        #expect(workspace.live.state == .empty)
    }

    // MARK: Crossing presentations

    @Test func nextCrossesToTheNextPresentationWhenAsked() {
        var (workspace, playlist) = fixture()
        workspace.advancesAcrossPresentations = true
        workspace.selectPlaylistItem(playlist.items[1].id)
        workspace.trigger(2)

        yes(workspace.next())

        // The empty presentation in between is skipped.
        #expect(workspace.live.state.slide?.text == "b1")
        #expect(workspace.selection == .init(presentationID: b.id, itemID: playlist.items[3].id))
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "b2")
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "a1")
        #expect(workspace.selection?.itemID == playlist.items[4].id)
    }

    @Test func nextStopsAtTheEndOfThePlaylist() {
        var (workspace, playlist) = fixture()
        workspace.advancesAcrossPresentations = true
        workspace.selectPlaylistItem(playlist.items[4].id)
        workspace.trigger(2)
        let before = workspace
        no(workspace.next())
        #expect(workspace == before)
    }

    @Test func previousCrossesToTheLastSlideOfThePreviousPresentation() {
        var (workspace, playlist) = fixture()
        workspace.advancesAcrossPresentations = true
        workspace.selectPlaylistItem(playlist.items[3].id)
        workspace.trigger(0)

        yes(workspace.previous())

        #expect(workspace.live.state.slide?.text == "a3")
        #expect(workspace.selection?.itemID == playlist.items[1].id)
        workspace.previous()
        workspace.previous()
        #expect(workspace.live.state.slide?.text == "a1")
        no(workspace.previous())
        #expect(workspace.live.state.slide?.text == "a1")
    }

    @Test func crossingNeedsThePresentationInThePlaylist() {
        var (workspace, _) = fixture()
        workspace.advancesAcrossPresentations = true
        workspace.selectPresentation(c.id)
        workspace.trigger(0)
        no(workspace.next())
        #expect(workspace.live.state.slide?.text == "c1")
        #expect(workspace.selectedPresentation == c)
    }

    // MARK: Clearing and preparing

    @Test func clearingKeepsWhatIsChosen() {
        var (workspace, _) = fixture()
        workspace.selectPresentation(a.id)
        workspace.trigger(0)
        workspace.setBackground(loop)

        workspace.clear(.background)
        #expect(workspace.live.state.background == nil)
        #expect(workspace.live.state.slide?.text == "a1")

        workspace.clearAll()
        #expect(workspace.live.state == .empty)
        #expect(workspace.selectedPresentation == a)
    }

    @Test func preparesTheChosenPresentationAndTheOneOnAir() {
        var (workspace, _) = fixture()
        #expect(workspace.slidesToPrepare.isEmpty)

        workspace.selectPresentation(a.id)
        #expect(workspace.slidesToPrepare.map(\.text) == ["a1", "a2", "a3"])

        workspace.trigger(0)
        #expect(workspace.slidesToPrepare.map(\.text) == ["a1", "a2", "a3"])

        workspace.selectPresentation(b.id)
        #expect(workspace.slidesToPrepare.map(\.text) == ["b1", "b2", "a1", "a2", "a3"])
        #expect(workspace.slidesToPrepare.allSatisfy { $0.style != nil })
    }

    @Test func whenCrossingIsOnTheNeighboursAreAlsoPrepared() {
        var (workspace, playlist) = fixture()
        workspace.selectPlaylistItem(playlist.items[3].id)
        #expect(workspace.slidesToPrepare.map(\.text) == ["b1", "b2"])

        workspace.advancesAcrossPresentations = true
        // Next is the second A (first slide); previous is the first A (last slide),
        // skipping the empty presentation in between.
        #expect(workspace.slidesToPrepare.map(\.text) == ["b1", "b2", "a1", "a3"])
    }

    @Test func nextStepsOverAChosenPresentationWithoutSlidesWhenCrossing() {
        var (workspace, playlist) = fixture()
        workspace.selectPlaylistItem(playlist.items[2].id)
        no(workspace.next())

        workspace.advancesAcrossPresentations = true
        yes(workspace.next())
        #expect(workspace.live.state.slide?.text == "b1")
        #expect(workspace.selection?.itemID == playlist.items[3].id)
    }
}
