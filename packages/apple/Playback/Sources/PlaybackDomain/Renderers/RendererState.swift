import Foundation

/// What a renderer reports about the media it was handed, as of one query.
public struct RendererState: Equatable, Sendable {
    /// What the renderer is doing, from its AVTransport state.
    public enum Activity: Equatable, Sendable {
        /// `PLAYING`.
        case playing
        /// `TRANSITIONING`: loading or buffering on the way to playing.
        case transitioning
        /// `PAUSED_PLAYBACK`.
        case paused
        /// `STOPPED`, which includes having played to the end.
        case stopped
        /// `NO_MEDIA_PRESENT`: it holds no media, as after the person leaves its player.
        case noMedia
    }

    public var activity: Activity
    /// The media it holds (its track URI), or nil when it reports none.
    public var media: URL?
    /// The time in the media, in seconds, or nil when it reports none.
    public var position: TimeInterval?
    /// The media's length in seconds, or nil until it knows.
    public var duration: TimeInterval?

    public init(
        activity: Activity,
        media: URL?,
        position: TimeInterval?,
        duration: TimeInterval?
    ) {
        self.activity = activity
        self.media = media
        self.position = position
        self.duration = duration
    }
}
