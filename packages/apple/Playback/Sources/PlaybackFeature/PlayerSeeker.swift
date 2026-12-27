import AVFoundation

/// Seeks a player exactly, and keeps the time a seek is headed for until the seek ends.
///
/// The player goes on reporting the old time until a seek lands, so without the target a second
/// quick skip would start from where the first one began, and the two wouldn't add up.
@MainActor
final class PlayerSeeker {
    private let player: AVPlayer
    /// Where the latest seek is headed, until it ends.
    private var target: TimeInterval?
    /// Counts seeks, so an earlier seek's end can't clear a later one's target.
    private var seeks = 0

    init(player: AVPlayer) {
        self.player = player
    }

    /// Where a seek in progress is headed, or else the player's time now, in seconds; 0 with no
    /// item.
    var currentTime: TimeInterval { target ?? player.currentSeconds }

    /// Seeks exactly to `time`, in seconds. A newer seek abandons this one, whether it comes from
    /// here, the player view or an AirPlay receiver.
    func seek(to time: TimeInterval) {
        seeks += 1
        let seek = seeks
        target = time
        let destination = CMTime(seconds: time, preferredTimescale: 600)
        player.seek(to: destination, toleranceBefore: .zero, toleranceAfter: .zero) {
            [weak self] _ in
            Task { @MainActor in self?.ended(seek) }
        }
    }

    /// Forgets a seek in progress, for when the player's item is replaced.
    func reset() {
        seeks += 1
        target = nil
    }

    private func ended(_ seek: Int) {
        // Landed or abandoned for a seek from elsewhere, the player's own time is right again.
        guard seek == seeks else { return }
        target = nil
    }
}
