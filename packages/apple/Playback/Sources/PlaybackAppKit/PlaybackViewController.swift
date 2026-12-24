import AVKit
import AppKit
import CocoaObservation
import Configurable
import DesignSystem
import Layout
import PlaybackFeature

/// The Playback feature's AppKit entry point: an empty state until a video opens, then AVKit's
/// player view, whose floating controls carry the AirPlay button.
///
/// A failed video leaves the player view without its player: on macOS 27.4, AVKit's controls
/// trap on the NaN timing a failed AirPlay session reports.
///
/// Dropping a video on it opens the video. The shell embeds it in a window, gives it the
/// window's model, and resolves its outputs.
public final class PlaybackViewController: ObservingViewController {
    private let model: PlaybackModel
    private let output: @MainActor (PlaybackOutput) -> Void
    private let playerView = AVPlayerView().configure {
        $0.controlsStyle = .floating
        $0.setAccessibilityIdentifier("playback.player")
    }
    private lazy var emptyState = EmptyStateView { [output] in output(.chooseVideo) }
    private let failure = FailureBanner()

    public init(model: PlaybackModel, output: @escaping @MainActor (PlaybackOutput) -> Void) {
        self.model = model
        self.output = output
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func loadView() {
        let model = model
        view = DropTargetView { model.open($0) }
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(playerView)
        playerView.pin(to: view)
        view.addSubview(emptyState)
        emptyState.pin(to: view)
        view.addSubview(failure)
        failure.layout {
            $0.centerXAnchor == view.centerXAnchor
            $0.bottomAnchor == view.bottomAnchor - Spacing.relaxed
            $0.leadingAnchor >= view.leadingAnchor + Spacing.relaxed
        }
    }

    override public func updateProperties() {
        super.updateProperties()
        let hasVideo = model.video != nil
        let failureMessage = model.failureMessage
        let player = failureMessage == nil ? model.player : nil
        emptyState.isHidden = hasVideo
        playerView.isHidden = !hasVideo
        // This runs again on every change it read; hand the player view a player only when it
        // changes.
        if playerView.player !== player { playerView.player = player }
        failure.message = failureMessage
    }
}
