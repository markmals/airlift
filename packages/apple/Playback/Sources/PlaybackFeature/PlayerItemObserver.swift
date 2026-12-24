import AVFoundation
import PlaybackDomain

/// Watches the item a player plays and reports, on the main actor, what the model mirrors: the
/// item failing, whether to load or partway through, and the transport after each change of
/// course.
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
        /// The item failed, with the error's description if it had one.
        case failed(String?)
        case transport
    }

    private let player: AVPlayer
    private let item: ObjectIdentifier
    private let report: (Change) -> Void
    private var observations: [NSKeyValueObservation] = []
    private var notifications: [any NSObjectProtocol] = []

    /// Starts watching `item`, which `player` plays, and calls `report` with each change.
    init(player: AVPlayer, item: AVPlayerItem, report: @escaping (Change) -> Void) {
        self.player = player
        self.item = ObjectIdentifier(item)
        self.report = report
        observations = [
            // KVO calls this on AVFoundation's threads, so it must not inherit main-actor
            // isolation from this initializer.
            item.observe(\.status) { @Sendable [weak self] item, _ in
                guard item.status == .failed else { return }
                let message = item.error?.localizedDescription
                Task { @MainActor in self?.deliver(.failed(message)) }
            },
            item.observe(\.duration, changeHandler: onChange(.transport)),
            player.observe(\.timeControlStatus, changeHandler: onChange(.transport)),
            player.observe(\.rate, changeHandler: onChange(.transport)),
            player.observe(\.isExternalPlaybackActive, changeHandler: onChange(.transport)),
        ]
        let center = NotificationCenter.default
        notifications = [
            center.addObserver(
                forName: AVPlayerItem.timeJumpedNotification,
                object: item,
                queue: nil
            ) { [weak self] _ in
                Task { @MainActor in self?.deliver(.transport) }
            },
            // A failure partway through, such as an AirPlay receiver giving up on the video.
            center.addObserver(
                forName: AVPlayerItem.failedToPlayToEndTimeNotification,
                object: item,
                queue: nil
            ) { [weak self] notification in
                let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey]
                let message = (error as? any Error)?.localizedDescription
                Task { @MainActor in self?.deliver(.failed(message)) }
            },
        ]
    }

    isolated deinit {
        notifications.forEach(NotificationCenter.default.removeObserver)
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
        let current = player.currentItem.map(ObjectIdentifier.init)
        switch event {
        case .failed(let message):
            // The player drops an item that fails partway, often before its failure gets here,
            // so only another item in its place makes the failure stale.
            guard current == item || current == nil else { return }
            report(.failed(message ?? "The video couldn't be played."))
        case .transport:
            // A replaced item's late changes say nothing about the open video.
            guard current == item else { return }
            report(.transport(player.currentTransport))
        }
    }
}
