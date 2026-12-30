import Foundation

/// Saves documents shortly after they stop changing.
///
/// Each change restarts the wait, so a burst of edits produces one write with
/// the latest state. A document that fails to save stays pending and is tried
/// again with the next change or `flush()`.
public actor Autosaver<Document: Identifiable & Sendable> where Document.ID: Sendable {
    public typealias Save = @Sendable (Document) async throws -> Void
    public typealias Sleep = @Sendable (Duration) async throws -> Void
    public typealias FailureHandler = @Sendable (Document, any Error) -> Void

    private let delay: Duration
    private let sleep: Sleep
    private let save: Save
    private let onFailure: FailureHandler?

    /// Latest unsaved state of each document.
    private var pending: [Document.ID: Document] = [:]
    private var timer: Task<Void, Never>?
    /// The batch being written, or the last one written. Batches run one after another.
    private var saving: Task<[Document.ID], Never>?
    /// The document whose write is in flight.
    private var writing: Document.ID?
    /// Callers of `discard(_:)` waiting for the write in flight to end.
    private var writeWaiters: [CheckedContinuation<Void, Never>] = []
    /// Documents dropped with `discard(_:)`; a failed write must not bring them back.
    private var discarded: Set<Document.ID> = []

    /// - Parameters:
    ///   - delay: Quiet time after the last change before saving.
    ///   - sleep: Waits for a duration; replaceable in tests.
    ///   - onFailure: Told about each write that fails.
    public init(
        delay: Duration = .seconds(1),
        sleep: @escaping Sleep = { try await Task.sleep(for: $0) },
        onFailure: FailureHandler? = nil,
        save: @escaping Save
    ) {
        self.delay = delay
        self.sleep = sleep
        self.onFailure = onFailure
        self.save = save
    }

    /// Whether some change has not reached the disk yet.
    public var hasPendingChanges: Bool {
        !pending.isEmpty
    }

    /// Records a changed document and restarts the wait.
    public func schedule(_ document: Document) {
        pending[document.id] = document
        discarded.remove(document.id)
        timer?.cancel()
        timer = Task { [delay, sleep] in
            do {
                try await sleep(delay)
            } catch {
                return  // Cancelled: a newer change or a flush took over.
            }
            guard !Task.isCancelled else { return }
            await self.saveBatch()
        }
    }

    /// Saves everything pending now, after any save already running has ended.
    /// Call before quitting.
    /// - Returns: Identifiers of the documents that could not be saved.
    @discardableResult
    public func flush() async -> [Document.ID] {
        timer?.cancel()
        timer = nil
        return await saveBatch()
    }

    /// Forgets the unsaved state of a document, so it is not written again, and
    /// waits for a write of it that had already started. Call it before
    /// deleting the document's file.
    public func discard(_ id: Document.ID) async {
        pending[id] = nil
        discarded.insert(id)
        if writing == id {
            await withCheckedContinuation { writeWaiters.append($0) }
        }
    }

    /// Waits for the save started by the timer, if any. For tests.
    func settle() async {
        await timer?.value
    }

    /// Writes what is pending once the batch before this one has ended, so two
    /// writes of the same document never overlap or land out of order.
    @discardableResult
    private func saveBatch() async -> [Document.ID] {
        let previous = saving
        let batch = Task { () -> [Document.ID] in
            _ = await previous?.value
            return await self.writePending()
        }
        saving = batch
        return await batch.value
    }

    private func writePending() async -> [Document.ID] {
        var failed: [Document.ID] = []
        // Taken one at a time: a document discarded meanwhile is simply not there.
        for id in Array(pending.keys) {
            guard let document = pending.removeValue(forKey: id) else { continue }
            writing = id
            do {
                try await save(document)
            } catch {
                failed.append(id)
                onFailure?(document, error)
                // Keep it for the next attempt, unless a newer state arrived
                // meanwhile or the document was dropped.
                if pending[id] == nil, !discarded.contains(id) {
                    pending[id] = document
                }
            }
            writing = nil
            let waiters = writeWaiters
            writeWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
        return failed
    }
}
