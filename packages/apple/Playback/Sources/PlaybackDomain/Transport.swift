import Foundation

/// How the player moves through the open video, as of its last change.
///
/// A transport changes only when playback changes course, so the time now is `position` plus
/// `rate` times the time elapsed since the change, capped at `duration`.
public struct Transport: Equatable, Sendable {
    /// Whether the person wants the video playing: true while it plays or waits for data, false
    /// once paused.
    public var isPlaying: Bool
    /// The time in the video, in seconds, when the transport last changed (a play, pause, rate
    /// change or jump in time).
    public var position: TimeInterval
    /// How fast time advances right now: the player's rate while it actually plays; 0 while
    /// paused or waiting for data.
    public var rate: Double
    /// The video's length in seconds, or nil until it is known (or when it is indefinite).
    public var duration: TimeInterval?

    public init(isPlaying: Bool, position: TimeInterval, rate: Double, duration: TimeInterval?) {
        self.isPlaying = isPlaying
        self.position = position
        self.rate = rate
        self.duration = duration
    }

    /// `time` clamped to the start of the video and, when known, its duration.
    public func clamped(_ time: TimeInterval) -> TimeInterval {
        let afterStart = max(time, 0)
        guard let duration else { return afterStart }
        return min(afterStart, duration)
    }
}
