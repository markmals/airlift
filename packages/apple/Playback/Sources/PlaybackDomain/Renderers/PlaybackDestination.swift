/// Where the open video plays: on this Mac, which AirPlay can route to a receiver, or on a DLNA
/// renderer that fetches the video itself.
public enum PlaybackDestination: Hashable, Sendable {
    case mac
    case renderer(MediaRenderer)
}
