import os

/// Timing for live operations. Intervals show up in Instruments under
/// "Points of Interest" for the app's subsystem.
public enum Signposts {
    nonisolated(unsafe) private static let signposter = OSSignposter(
        subsystem: "app.bossview.BossView",
        category: .pointsOfInterest
    )

    /// Runs `body` inside a signpost interval and returns how long it took.
    @discardableResult
    public static func measure(_ name: StaticString, _ body: () -> Void) -> Duration {
        let state = signposter.beginInterval(name)
        let start = ContinuousClock.now
        body()
        let elapsed = ContinuousClock.now - start
        signposter.endInterval(name, state)
        return elapsed
    }

    public static func milliseconds(_ duration: Duration) -> Double {
        let (seconds, attoseconds) = duration.components
        return Double(seconds) * 1_000 + Double(attoseconds) / 1e15
    }
}
