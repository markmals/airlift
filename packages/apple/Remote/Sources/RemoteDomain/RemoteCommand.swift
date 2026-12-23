import Foundation

/// What a remote asks a Mac's Airlift to do with the open video.
///
/// Play and pause are separate commands rather than a toggle, so a remote showing stale state
/// can't invert what the person meant. Skip is relative and the Mac resolves it against its own
/// current time, which a remote only estimates.
public enum RemoteCommand: Codable, Equatable, Sendable {
    case play
    case pause
    /// Move to a time in the video, in seconds; the Mac clamps it to the video.
    case seek(to: TimeInterval)
    /// Move by a signed number of seconds from wherever the Mac's player is.
    case skip(by: TimeInterval)
}
