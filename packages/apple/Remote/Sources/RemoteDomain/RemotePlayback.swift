import Foundation

/// What a Mac's Airlift is doing with its open video, as it tells its remotes.
public enum RemotePlayback: Codable, Equatable, Sendable {
    /// No video is open.
    case nothingOpen
    /// Airlift is getting `title` ready to play.
    case preparing(title: String)
    /// The player has `title`, moving as `transport` says.
    case ready(title: String, transport: RemoteTransport)
    /// Opening or playing failed; `message` is Airlift's explanation.
    case failed(title: String?, message: String)

    /// The transport while a video is ready; nil otherwise.
    public var transport: RemoteTransport? {
        if case .ready(_, let transport) = self { transport } else { nil }
    }
}

/// How a Mac's player moves through the open video, as of the moment the Mac sent it.
public struct RemoteTransport: Codable, Equatable, Sendable {
    /// Whether the person wants the video playing: true while it plays or waits for data.
    public var isPlaying: Bool
    /// The time in the video, in seconds, when the Mac sent this.
    public var position: TimeInterval
    /// How fast time advances: the player's rate while it actually plays, 0 otherwise.
    public var rate: Double
    /// The video's length in seconds, or nil while it is unknown.
    public var duration: TimeInterval?

    public init(isPlaying: Bool, position: TimeInterval, rate: Double, duration: TimeInterval?) {
        self.isPlaying = isPlaying
        self.position = position
        self.rate = rate
        self.duration = duration
    }

    /// The position `elapsed` after the Mac sent this: advanced at ``rate`` and kept between the
    /// start and, when known, the duration.
    public func position(after elapsed: Duration) -> TimeInterval {
        let seconds =
            Double(elapsed.components.seconds)
            + Double(elapsed.components.attoseconds) / 1e18
        let advanced = max(0, position + rate * seconds)
        return duration.map { min(advanced, $0) } ?? advanced
    }
}
