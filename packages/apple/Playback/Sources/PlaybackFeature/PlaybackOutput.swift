/// A request that leaves the Playback feature. The application shell resolves it.
public enum PlaybackOutput: Equatable, Sendable {
    /// Let the person choose a video to open.
    case chooseVideo
}
