import AppKit
import CocoaObservation
import Configurable
import DesignSystem
import Layout
import PlaybackDomain
import PlaybackFeature

/// What the window shows while a TV plays the video in place of this Mac: which TV, the video's
/// title, and controls that drive the TV through the model, with the time read from the model as
/// it passes.
final class RendererPlaybackView: ObservingView {
    private static let skipInterval: TimeInterval = 10

    let status = NSTextField(labelWithString: "").configure {
        $0.setAccessibilityIdentifier("playback.renderer.status")
        $0.font = .preferredFont(forTextStyle: .title2).bold
        $0.lineBreakMode = .byTruncatingTail
    }
    let skipBack: ActionButton
    let playPause: ActionButton
    let skipForward: ActionButton
    let scrubber: ScrubberSlider
    let elapsed = TimeLabel(identifier: "playback.renderer.time")
    let remaining = TimeLabel(identifier: "playback.renderer.remaining")
    let playOnMac: ActionButton

    private let model: PlaybackModel
    private let videoTitle = NSTextField(labelWithString: "").configure {
        $0.textColor = .secondaryLabelColor
        $0.lineBreakMode = .byTruncatingMiddle
    }
    private let connecting = NSProgressIndicator().configure {
        $0.style = .spinning
        $0.controlSize = .small
        $0.isDisplayedWhenStopped = false
    }
    /// Moves the time on screen while the view shows; the model's time isn't observable.
    private var ticker: Timer?

    init(model: PlaybackModel) {
        self.model = model
        skipBack = ActionButton(symbol: "gobackward.10", label: "Skip Back", pointSize: 20) {
            model.skip(by: -Self.skipInterval)
        }.configure { $0.setAccessibilityIdentifier("playback.renderer.skipBack") }
        playPause = ActionButton(symbol: "play.fill", label: "Play", pointSize: 28) {
            if model.transport?.isPlaying == true { model.pause() } else { model.play() }
        }.configure { $0.setAccessibilityIdentifier("playback.renderer.playPause") }
        skipForward = ActionButton(symbol: "goforward.10", label: "Skip Forward", pointSize: 20) {
            model.skip(by: Self.skipInterval)
        }.configure { $0.setAccessibilityIdentifier("playback.renderer.skipForward") }
        scrubber = ScrubberSlider { model.seek(to: $0) }.configure {
            $0.setAccessibilityIdentifier("playback.renderer.scrubber")
            $0.setAccessibilityLabel("Time")
        }
        playOnMac = ActionButton(title: "Play on This Mac") { model.play(on: .mac) }.configure {
            $0.setAccessibilityIdentifier("playback.renderer.mac")
        }
        super.init(frame: .zero)
        setAccessibilityIdentifier("playback.renderer")
        layOut()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateProperties() {
        super.updateProperties()
        guard case .renderer(let renderer) = model.destination else { return }
        let transport = model.transport
        let isConnecting = transport == nil
        status.stringValue =
            isConnecting ? "Connecting to \(renderer.name)…" : "Playing on \(renderer.name)"
        videoTitle.stringValue = model.title ?? ""
        if isConnecting {
            connecting.startAnimation(nil)
        } else {
            connecting.stopAnimation(nil)
        }
        for control in [skipBack, playPause, skipForward, scrubber] as [NSControl] {
            control.isEnabled = !isConnecting
        }
        if transport?.isPlaying == true {
            playPause.setSymbol("pause.fill", label: "Pause")
        } else {
            playPause.setSymbol("play.fill", label: "Play")
        }
        scrubber.maxValue = transport?.duration ?? 0
        showTime()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateTicker()
    }

    override func viewDidHide() {
        super.viewDidHide()
        updateTicker()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateTicker()
    }

    private func updateTicker() {
        let shows = window != nil && !isHiddenOrHasHiddenAncestor
        guard shows != (ticker != nil) else { return }
        ticker?.invalidate()
        ticker = nil
        guard shows else { return }
        // Scheduled in the default mode only, so it waits while the person drags the scrubber.
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.showTime() }
        }
    }

    private func showTime() {
        let time = model.currentTime
        let duration = model.transport?.duration
        if !scrubber.isTracking { scrubber.doubleValue = time }
        elapsed.show(time)
        remaining.show(duration.map { -max($0 - time, 0) })
    }

    private func layOut() {
        let symbol = NSImageView().configure {
            $0.image = NSImage(systemSymbolName: "tv", accessibilityDescription: nil)
            $0.symbolConfiguration = .init(pointSize: 44, weight: .regular)
            $0.contentTintColor = .tertiaryLabelColor
        }
        let heading = NSStackView(orientation: .horizontal, spacing: Spacing.standard) {
            connecting
            status
        }
        let buttons = NSStackView(orientation: .horizontal, spacing: Spacing.relaxed) {
            skipBack
            playPause
            skipForward
        }
        let timeline = NSStackView(orientation: .horizontal, spacing: Spacing.standard) {
            elapsed
            scrubber
            remaining
        }
        let stack = NSStackView(
            orientation: .vertical,
            alignment: .centerX,
            spacing: Spacing.standard
        ) {
            symbol
            heading
            videoTitle
            buttons
            timeline
            playOnMac
        }
        stack.setCustomSpacing(Spacing.relaxed, after: symbol)
        stack.setCustomSpacing(Spacing.relaxed, after: videoTitle)
        stack.setCustomSpacing(Spacing.relaxed, after: timeline)
        addSubview(stack)
        stack.layout {
            $0.centerXAnchor == centerXAnchor
            $0.centerYAnchor == centerYAnchor
            $0.leadingAnchor >= leadingAnchor + Spacing.relaxed
        }
        timeline.layout {
            $0.widthAnchor == 420
        }
    }
}

/// A time in the video, such as `12:04` or `1:02:31`, in digits that don't shift as they change;
/// a negative time counts down to the end.
final class TimeLabel: NSTextField {
    init(identifier: String) {
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBordered = false
        drawsBackground = false
        font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        textColor = .secondaryLabelColor
        setAccessibilityIdentifier(identifier)
        setContentHuggingPriority(.required, for: .horizontal)
        show(nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows `time` in seconds, or dashes while it is unknown.
    func show(_ time: TimeInterval?) {
        guard let time else {
            stringValue = "--:--"
            return
        }
        let magnitude = Duration.seconds(abs(time).rounded(.down))
        let pattern: Duration.TimeFormatStyle.Pattern =
            abs(time) >= 3600 ? .hourMinuteSecond : .minuteSecond
        let text = magnitude.formatted(.time(pattern: pattern))
        stringValue = time < 0 ? "-\(text)" : text
    }
}
