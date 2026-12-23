import AVFoundation
import PlaybackDomain

/// Watches the item a player plays and reports, on the main actor, what the model mirrors: the
/// item failing, and the transport after each change of course.
///
/// A change of course is a change in the player's time control status or rate, the item's
/// duration becoming known, a jump in the item's time (any seek, whoever asked for it), or
/// playback moving to or from an AirPlay receiver. Ordinary time passing reports nothing. Once
/// another item replaces this one, nothing more is reported, not even changes already on their
/// way.
@MainActor
final class PlayerItemObserver {
    /// What the observer reports.
    enum Change {
        /// The item can't be played, for this reason.
        case failed(String)
        /// Playback changed course; this is the transport now.
        case transport(Transport)
    }

    private enum Event {
        case status
        case transport
    }

    private let player: AVPlayer
    private let item: ObjectIdentifier
    private let report: (Change) -> Void
    private var observations: [NSKeyValueObservation] = []
    private var timeJumps: (any NSObjectProtocol)?

    /// Starts watching `item`, which `player` plays, and calls `report` with each change.
    init(player: AVPlayer, item: AVPlayerItem, report: @escaping (Change) -> Void) {
        self.player = player
        self.item = ObjectIdentifier(item)
        self.report = report
        observations = [
            item.observe(\.status, changeHandler: onChange(.status)),
            item.observe(\.duration, changeHandler: onChange(.transport)),
            player.observe(\.timeControlStatus, changeHandler: onChange(.transport)),
            player.observe(\.rate, changeHandler: onChange(.transport)),
            player.observe(\.isExternalPlaybackActive, changeHandler: onChange(.transport)),
        ]
        timeJumps = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.timeJumpedNotification,
            object: item,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor in self?.deliver(.transport) }
        }
    }

    isolated deinit {
        if let timeJumps { NotificationCenter.default.removeObserver(timeJumps) }
    }

    /// A change handler that delivers `event` on the main actor, wherever AVFoundation calls it.
    private func onChange<Object, Value>(
        _ event: Event
    ) -> @Sendable (Object, NSKeyValueObservedChange<Value>) -> Void {
        { [weak self] _, _ in
            Task { @MainActor in self?.deliver(event) }
        }
    }

    private func deliver(_ event: Event) {
        // A replaced item's late changes say nothing about the open video.
        guard let current = player.currentItem, ObjectIdentifier(current) == item else { return }
        switch event {
        case .status:
            guard current.status == .failed else { return }
            report(.failed(current.error?.localizedDescription ?? "The video couldn't be played."))
        case .transport:
            report(.transport(player.currentTransport))
        }
    }
}
