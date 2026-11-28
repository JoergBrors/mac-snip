import Foundation

protocol Countdowning: Sendable {
    /// Counts down from `seconds` to 0, calling `onTick` with the remaining seconds (first call: `seconds`).
    /// Throws `CancellationError` when the surrounding task is cancelled.
    func run(seconds: Int, tickInterval: Duration,
             onTick: @MainActor @Sendable (Int) -> Void) async throws
}

/// Monotonic, drift-free countdown: ticks are scheduled against absolute `ContinuousClock` deadlines.
struct CountdownService: Countdowning {
    func run(seconds: Int, tickInterval: Duration = .seconds(1),
             onTick: @MainActor @Sendable (Int) -> Void) async throws {
        try Task.checkCancellation()
        await onTick(seconds)
        guard seconds > 0 else { return }
        let clock = ContinuousClock()
        let start = clock.now
        for i in 1...seconds {
            try await clock.sleep(until: start + tickInterval * i)
            try Task.checkCancellation()
            await onTick(seconds - i)
        }
    }
}
