import Foundation
import PlaybackFeature
import Synchronization

/// The harness's publisher: it serves nothing. It hands back the file's own URL, at once, after
/// two seconds or with a failure, so the feature's loading, error and superseded-open behavior can
/// be tried by hand. Videos play locally; AirPlay to a receiver that refuses local media fails,
/// which is what the product's media server exists to fix.
final class FixturePublisher: MediaPublisher {
    enum Behavior: String, CaseIterable, Sendable {
        case instant = "Instant"
        case slow = "Slow (2 seconds)"
        case failing = "Failing"
    }

    struct Unavailable: LocalizedError {
        var errorDescription: String? { "The fixture publisher is set to fail." }
    }

    private let current = Mutex(Behavior.instant)

    var behavior: Behavior {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    func publish(_ file: URL) async throws -> URL {
        switch behavior {
        case .instant:
            break
        case .slow:
            try await Task.sleep(for: .seconds(2))
        case .failing:
            throw Unavailable()
        }
        return file
    }

    func withdraw(_ url: URL) {}
}
