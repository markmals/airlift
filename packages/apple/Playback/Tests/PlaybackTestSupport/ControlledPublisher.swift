import Foundation
import PlaybackFeature
import Synchronization

/// A publisher whose publishes finish only when a test says so, in whatever order it chooses.
///
/// A publish ignores cancellation, the way a slow server start can finish after a newer open has
/// begun, so a test can prove the model drops it.
public final class ControlledPublisher: MediaPublisher {
    private struct State {
        var requests: [URL] = []
        var withdrawn: [URL] = []
        var pending: [Int: CheckedContinuation<URL, any Error>] = [:]
    }

    private let state = Mutex(State())

    public init() {}

    /// The files asked for, in order.
    public var requests: [URL] { state.withLock { $0.requests } }
    /// The URLs withdrawn, in order.
    public var withdrawn: [URL] { state.withLock { $0.withdrawn } }

    public func publish(_ file: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            state.withLock {
                $0.pending[$0.requests.count] = continuation
                $0.requests.append(file)
            }
        }
    }

    public func withdraw(_ url: URL) {
        state.withLock { $0.withdrawn.append(url) }
    }

    /// Finishes request number `request`, counting from zero, with `url`.
    public func respond(to request: Int, with url: URL) {
        state.withLock { $0.pending.removeValue(forKey: request) }?.resume(returning: url)
    }

    /// Fails request number `request`, counting from zero, with `error`.
    public func fail(_ request: Int, with error: any Error) {
        state.withLock { $0.pending.removeValue(forKey: request) }?.resume(throwing: error)
    }
}

/// A publishing failure with a readable description.
public struct NetworkUnavailable: LocalizedError {
    public init() {}

    public var errorDescription: String? { "The network is unavailable." }
}

/// Files and URLs for the suites. Nothing is read from these paths.
public enum Clips {
    public static let first = URL(fileURLWithPath: "/Videos/Dig - S01E01.mp4")
    public static let second = URL(fileURLWithPath: "/Videos/Dig - S01E02.mp4")

    /// A URL the player can't fetch soon, so playback stays pending for a whole test:
    /// 192.0.2.0/24 is reserved for documentation and routes nowhere.
    public static func published(_ name: String) -> URL {
        URL(string: "http://192.0.2.1:8000/media/\(name).mp4")!
    }
}
