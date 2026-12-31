import Foundation
import PlaybackDomain
import PlaybackFeature
import Synchronization

/// The harness's DLNA renderers: nothing on the network. A search takes a second and finds two
/// pretend TVs. One plays whatever it is handed, keeping time as a TV would, so the TV controls
/// and the TV's own remote can be tried by hand; the other refuses every video, to show the
/// failure.
final class FixtureRenderers: MediaRenderers {
    static let working = MediaRenderer(
        id: "uuid:fixture-living-room",
        name: "Living Room TV",
        controlURL: URL(string: "http://192.0.2.2:1842/control")!
    )
    static let refusing = MediaRenderer(
        id: "uuid:fixture-refusing",
        name: "TV That Refuses Videos",
        controlURL: URL(string: "http://192.0.2.3:1842/control")!
    )

    struct Refused: LocalizedError {
        var errorDescription: String? { "TV That Refuses Videos refused the video (714)." }
    }

    /// The pretend TV's playback: where it was when it last changed course, and since when.
    private struct Playback {
        var media: URL?
        var isPlaying = false
        var position: TimeInterval = 0
        var since = ContinuousClock.now
        let duration: TimeInterval = 2400

        var time: TimeInterval {
            let elapsed = isPlaying ? (ContinuousClock.now - since).seconds : 0
            return min(position + elapsed, duration)
        }

        mutating func move(playing: Bool? = nil, to time: TimeInterval? = nil) {
            position = time ?? self.time
            isPlaying = playing ?? isPlaying
            since = .now
        }
    }

    private let playback = Mutex(Playback())

    func search() async throws -> [MediaRenderer] {
        try await Task.sleep(for: .seconds(1))
        return [Self.working, Self.refusing]
    }

    func load(_ media: URL, title: String, on renderer: MediaRenderer) async throws {
        guard renderer == Self.working else { throw Refused() }
        try await Task.sleep(for: .seconds(1))
        playback.withLock {
            $0.media = media
            $0.move(playing: false, to: 0)
        }
    }

    func play(on renderer: MediaRenderer) async throws {
        playback.withLock { $0.move(playing: true) }
    }

    func pause(on renderer: MediaRenderer) async throws {
        playback.withLock { $0.move(playing: false) }
    }

    func seek(to time: TimeInterval, on renderer: MediaRenderer) async throws {
        playback.withLock { $0.move(to: time) }
    }

    func stop(on renderer: MediaRenderer) async throws {
        playback.withLock { $0.move(playing: false) }
    }

    func state(of renderer: MediaRenderer) async throws -> RendererState {
        playback.withLock {
            RendererState(
                activity: $0.media == nil ? .noMedia : $0.isPlaying ? .playing : .paused,
                media: $0.media,
                position: $0.time.rounded(.down),
                duration: $0.duration
            )
        }
    }
}

extension Duration {
    fileprivate var seconds: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
