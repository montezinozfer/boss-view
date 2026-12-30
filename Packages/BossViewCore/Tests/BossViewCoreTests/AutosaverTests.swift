import Foundation
import Testing

@testable import BossViewCore

@Suite struct AutosaverTests {
    private struct Doc: Identifiable, Sendable, Equatable {
        var id: Int
        var text: String
    }

    private struct WriteFailed: Error {}

    /// Records what was saved, and can be told to fail.
    private actor Disk {
        var saved: [Doc] = []
        var failing = false
        var reported = 0

        func write(_ doc: Doc) throws {
            if failing { throw WriteFailed() }
            saved.append(doc)
        }

        func setFailing(_ value: Bool) { failing = value }
        func noteFailure() { reported += 1 }
    }

    /// A wait that only ends when cancelled: nothing is saved until `flush()`.
    private static let never: Autosaver<Doc>.Sleep = { _ in try await Task.sleep(for: .seconds(3600)) }
    /// A wait that ends at once.
    private static let immediate: Autosaver<Doc>.Sleep = { _ in }

    private func autosaver(_ disk: Disk, sleep: @escaping Autosaver<Doc>.Sleep) -> Autosaver<Doc> {
        Autosaver(
            sleep: sleep,
            onFailure: { _, _ in Task { await disk.noteFailure() } },
            save: { try await disk.write($0) }
        )
    }

    @Test func savesAfterTheWait() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.immediate)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.settle()
        #expect(await disk.saved == [Doc(id: 1, text: "a")])
        #expect(await !saver.hasPendingChanges)
    }

    @Test func nothingIsSavedBeforeTheWaitEnds() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        await saver.schedule(Doc(id: 1, text: "a"))
        #expect(await disk.saved.isEmpty)
        #expect(await saver.hasPendingChanges)
        await saver.flush()
    }

    @Test func aBurstOfChangesIsOneWriteWithTheLatestState() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        for text in ["a", "ab", "abc"] {
            await saver.schedule(Doc(id: 1, text: text))
        }
        let failed = await saver.flush()
        #expect(failed.isEmpty)
        #expect(await disk.saved == [Doc(id: 1, text: "abc")])
    }

    @Test func eachDocumentIsSavedOnce() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.schedule(Doc(id: 2, text: "b"))
        await saver.schedule(Doc(id: 1, text: "a2"))
        await saver.flush()
        let saved = await disk.saved.sorted { $0.id < $1.id }
        #expect(saved == [Doc(id: 1, text: "a2"), Doc(id: 2, text: "b")])
    }

    @Test func flushWithNothingPendingWritesNothing() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        let failed = await saver.flush()
        #expect(failed.isEmpty)
        #expect(await disk.saved.isEmpty)
    }

    @Test func flushDoesNotSaveTwice() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.flush()
        await saver.flush()
        #expect(await disk.saved.count == 1)
    }

    @Test func aFailedWriteIsReportedAndKept() async {
        let disk = Disk()
        await disk.setFailing(true)
        let saver = autosaver(disk, sleep: Self.never)
        await saver.schedule(Doc(id: 1, text: "a"))

        let failed = await saver.flush()
        #expect(failed == [1])
        #expect(await saver.hasPendingChanges)

        await disk.setFailing(false)
        let retried = await saver.flush()
        #expect(retried.isEmpty)
        #expect(await disk.saved == [Doc(id: 1, text: "a")])
        #expect(await !saver.hasPendingChanges)
    }

    @Test func aFailedWriteIsRetriedWithTheNextChange() async {
        let disk = Disk()
        await disk.setFailing(true)
        let saver = autosaver(disk, sleep: Self.immediate)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.settle()
        #expect(await disk.saved.isEmpty)

        await disk.setFailing(false)
        await saver.schedule(Doc(id: 2, text: "b"))
        await saver.settle()
        let saved = await disk.saved.sorted { $0.id < $1.id }
        #expect(saved == [Doc(id: 1, text: "a"), Doc(id: 2, text: "b")])
    }

    @Test func aDiscardedDocumentIsNotSaved() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.schedule(Doc(id: 2, text: "b"))

        await saver.discard(1)
        await saver.flush()

        #expect(await disk.saved == [Doc(id: 2, text: "b")])
        #expect(await saver.hasPendingChanges == false)
    }

    @Test func aDiscardedDocumentCanBeScheduledAgain() async {
        let disk = Disk()
        let saver = autosaver(disk, sleep: Self.never)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.discard(1)
        await saver.schedule(Doc(id: 1, text: "b"))
        await saver.flush()
        #expect(await disk.saved == [Doc(id: 1, text: "b")])
    }

    @Test func worksWithTheLibraryStore() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("bossview-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LibraryStore(root: root)
        let saver = Autosaver<Presentation>(sleep: { _ in try await Task.sleep(for: .seconds(3600)) }) {
            try await store.save($0)
        }

        var presentation = Presentation(title: "Canción", lyrics: "a")
        presentation.modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        await saver.schedule(presentation)
        presentation.slides.append(Slide(text: "b"))
        await saver.schedule(presentation)
        await saver.flush()

        let contents = try await LibraryStore(root: root).load()
        #expect(contents.presentations == [presentation])
    }
}
