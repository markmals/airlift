import Synchronization

/// A clock reading a test moves by hand.
public final class ManualNow: Sendable {
    private let instant: Mutex<ContinuousClock.Instant>

    public init(_ start: ContinuousClock.Instant = .now) {
        instant = Mutex(start)
    }

    /// The current reading.
    public var now: ContinuousClock.Instant { instant.withLock { $0 } }

    /// Moves the reading forward by `duration`.
    public func advance(by duration: Duration) {
        instant.withLock { $0 += duration }
    }
}
