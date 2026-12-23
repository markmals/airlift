#if os(iOS)
import Foundation

/// Times in the video as people read them: `12:04`, or `1:02:03` from an hour on.
enum PlaybackTime {
    static func text(_ seconds: TimeInterval) -> String {
        let duration = Duration.seconds(max(0, seconds.rounded(.down)))
        let pattern: Duration.TimeFormatStyle.Pattern =
            seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return duration.formatted(.time(pattern: pattern))
    }

    /// `12:04 of 51:30`, for VoiceOver; just the time while the length is unknown.
    static func spoken(_ position: TimeInterval, of duration: TimeInterval?) -> String {
        guard let duration else { return text(position) }
        return "\(text(position)) of \(text(duration))"
    }
}
#endif
