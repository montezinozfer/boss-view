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
    /// Documents dropped with `discard(_:)` while a write of theirs could still fail.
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

    /// Saves everything pending now. Call before quitting.
    /// - Returns: Identifiers of the documents that could not be saved.
    @discardableResult
    public func flush() async -> [Document.ID] {
        timer?.cancel()
        timer = nil
        return await saveBatch()
    }

    /// Forgets the unsaved state of a document, so it is not written again.
    /// Call it before deleting the document's file.
    public func discard(_ id: Document.ID) {
        pending[id] = nil
        discarded.insert(id)
    }

    /// Waits for the save started by the timer, if any. For tests.
    func settle() async {
        await timer?.value
    }

    @discardableResult
    private func saveBatch() async -> [Document.ID] {
        let batch = pending
        pending.removeAll()
        // Only a write in this batch can bring a discarded document back.
        discarded.removeAll()
        var failed: [Document.ID] = []
        for (id, document) in batch {
            do {
                try await save(document)
            } catch {
                failed.append(id)
                onFailure?(document, error)
                // Keep it for the next attempt, unless a newer state arrived meanwhile.
                if pending[id] == nil, !discarded.contains(id) {
                    pending[id] = document
                }
            }
        }
        return failed
    }
}
