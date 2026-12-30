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

    /// A disk whose writes wait until they are let through, and can fail.
    private actor SlowDisk {
        var log: [String] = []
        var failing: Set<String> = []
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var started = 0

        func write(_ doc: Doc) async throws {
            started += 1
            await withCheckedContinuation { waiters.append($0) }
            if failing.contains(doc.text) {
                log.append("fail \(doc.text)")
                throw WriteFailed()
            }
            log.append("write \(doc.text)")
        }

        func delete(_ id: Int) { log.append("delete \(id)") }
        func fail(_ text: String) { failing.insert(text) }

        /// Lets the oldest waiting write go on.
        func release() {
            if !waiters.isEmpty { waiters.removeFirst().resume() }
        }

        func waitForWrites(_ count: Int) async {
            while started < count { await Task.yield() }
        }
    }

    private func slowSaver(_ disk: SlowDisk) -> Autosaver<Doc> {
        Autosaver(sleep: Self.never, save: { try await disk.write($0) })
    }

    @Test func flushWaitsForASaveAlreadyRunning() async {
        let disk = SlowDisk()
        let saver = slowSaver(disk)
        await saver.schedule(Doc(id: 1, text: "a"))
        let first = Task { await saver.flush() }
        await disk.waitForWrites(1)

        let second = Task { await saver.flush() }
        for _ in 0..<50 { await Task.yield() }
        #expect(await disk.log.isEmpty)

        await disk.release()
        _ = await first.value
        _ = await second.value
        #expect(await disk.log == ["write a"])
    }

    @Test func discardWaitsForTheWriteInFlightSoTheDeleteComesLast() async {
        let disk = SlowDisk()
        let saver = slowSaver(disk)
        await saver.schedule(Doc(id: 1, text: "a"))
        let flush = Task { await saver.flush() }
        await disk.waitForWrites(1)

        let delete = Task {
            await saver.discard(1)
            await disk.delete(1)
        }
        for _ in 0..<50 { await Task.yield() }
        await disk.release()
        _ = await flush.value
        await delete.value

        #expect(await disk.log == ["write a", "delete 1"])
        #expect(await saver.hasPendingChanges == false)
    }

    @Test func aDocumentDiscardedDuringABatchIsNotWritten() async {
        let disk = SlowDisk()
        let saver = slowSaver(disk)
        await saver.schedule(Doc(id: 1, text: "a"))
        await saver.schedule(Doc(id: 2, text: "b"))
        let flush = Task { await saver.flush() }
        await disk.waitForWrites(1)

        // One of them is being written. Dropping both must stop the other one
        // from ever reaching the disk.
        let first = Task { await saver.discard(1) }
        let second = Task { await saver.discard(2) }
        // The one not being written leaves the queue at once.
        while await saver.hasPendingChanges { await Task.yield() }
        await disk.release()
        _ = await flush.value
        await first.value
        await second.value

        #expect(await disk.log.count == 1)
        #expect(await saver.hasPendingChanges == false)
    }

    @Test func aFailedWriteOfADiscardedDocumentIsNotRetried() async {
        let disk = SlowDisk()
        let saver = slowSaver(disk)
        await disk.fail("a")
        await saver.schedule(Doc(id: 1, text: "a"))
        let flush = Task { await saver.flush() }
        await disk.waitForWrites(1)

        let discard = Task { await saver.discard(1) }
        for _ in 0..<50 { await Task.yield() }
        await disk.release()
        _ = await flush.value
        await discard.value

        #expect(await saver.hasPendingChanges == false)
    }

    @Test func aFailedOldWriteDoesNotReplaceANewerState() async {
        let disk = SlowDisk()
        let saver = slowSaver(disk)
        await disk.fail("v1")
        await saver.schedule(Doc(id: 1, text: "v1"))
        let first = Task { await saver.flush() }
        await disk.waitForWrites(1)

        await saver.schedule(Doc(id: 1, text: "v2"))
        let second = Task { await saver.flush() }
        for _ in 0..<50 { await Task.yield() }
        await disk.release()
        _ = await first.value
        await disk.waitForWrites(2)
        await disk.release()
        _ = await second.value

        #expect(await disk.log == ["fail v1", "write v2"])
        #expect(await saver.hasPendingChanges == false)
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
