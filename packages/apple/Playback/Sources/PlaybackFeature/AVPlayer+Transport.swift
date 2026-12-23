import AVFoundation
import PlaybackDomain

extension AVPlayer {
    /// The time in the current item now, in seconds; 0 with no item, or before it has a time.
    var currentSeconds: TimeInterval {
        guard currentItem != nil else { return 0 }
        return currentTime().finiteSeconds ?? 0
    }

    /// The player's transport as it stands now.
    var currentTransport: Transport {
        let status = timeControlStatus
        return Transport(
            isPlaying: status != .paused,
            position: currentSeconds,
            rate: status == .playing ? Double(rate) : 0,
            duration: currentItem?.duration.finiteSeconds
        )
    }
}

extension CMTime {
    /// The time in seconds, or nil when it is invalid, indefinite or infinite.
    fileprivate var finiteSeconds: TimeInterval? {
        isNumeric ? seconds : nil
    }
}
