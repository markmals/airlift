#if os(iOS)
import Configurable
import DesignSystem
import Layout
import UIKit

/// The open video's title, its position and length, the scrubber, and the transport buttons.
/// It shows what it is given; the view controller wires its actions to the model.
final class PlaybackControlsView: UIView {
    let titleLabel = UILabel().configure {
        $0.accessibilityIdentifier = "remote.title"
        $0.font = .preferredFont(forTextStyle: .title2).withTraits(.traitBold)
        $0.adjustsFontForContentSizeCategory = true
        $0.textAlignment = .center
        $0.numberOfLines = 0
        $0.accessibilityTraits.insert(.header)
    }
    let scrubber = ScrubberSlider()
    let timeLabel = UILabel.time(identifier: "remote.time")
    let durationLabel = UILabel.time(identifier: "remote.duration")
    let skipBack = UIButton.transport(
        symbol: "gobackward.10",
        identifier: "remote.skipBack",
        label: "Skip Back 10 Seconds"
    )
    let playPause = UIButton(configuration: .filled()).configure {
        $0.accessibilityIdentifier = "remote.playPause"
        $0.configuration?.cornerStyle = .capsule
        $0.configuration?.preferredSymbolConfigurationForImage = .init(
            pointSize: 30,
            weight: .semibold
        )
    }
    let skipForward = UIButton.transport(
        symbol: "goforward.10",
        identifier: "remote.skipForward",
        label: "Skip Forward 10 Seconds"
    )

    override init(frame: CGRect) {
        super.init(frame: frame)
        let times = LayoutStackView(axis: .horizontal, spacing: Spacing.standard) {
            timeLabel
            UIView.spacer()
            durationLabel
        }
        let timeline = LayoutStackView(axis: .vertical, spacing: Spacing.tight) {
            scrubber
            times
        }
        let buttons = LayoutStackView(
            axis: .horizontal,
            alignment: .center,
            spacing: Spacing.relaxed * 2
        ) {
            skipBack
            playPause
            skipForward
        }
        let stack = LayoutStackView(
            axis: .vertical,
            alignment: .center,
            spacing: Spacing.relaxed * 2
        ) {
            titleLabel
            timeline
            buttons
        }
        addSubview(stack)
        stack.pin(to: self)
        titleLabel.layout { $0.widthAnchor == stack.widthAnchor }
        timeline.layout { $0.widthAnchor == stack.widthAnchor }
        playPause.frame(76)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows whether the video plays: the button offers the opposite.
    func showPlaying(_ isPlaying: Bool) {
        playPause.configuration?.image = UIImage(systemName: isPlaying ? "pause.fill" : "play.fill")
        playPause.accessibilityLabel = isPlaying ? "Pause" : "Play"
    }

    /// Shows the video's length, which sets the scrubber's range; an unknown length disables
    /// scrubbing.
    func showDuration(_ duration: TimeInterval?) {
        scrubber.maximumValue = Float(duration ?? 0)
        scrubber.isEnabled = duration != nil
        durationLabel.text = duration.map(PlaybackTime.text) ?? "--:--"
    }

    /// Shows the time in the video. While the person drags the scrubber, the label follows the
    /// finger and the scrubber stays where they put it.
    func showPosition(_ position: TimeInterval, duration: TimeInterval?) {
        if scrubber.isTracking {
            timeLabel.text = PlaybackTime.text(TimeInterval(scrubber.value))
        } else {
            scrubber.value = Float(position)
            timeLabel.text = PlaybackTime.text(position)
        }
        scrubber.accessibilityValue = PlaybackTime.spoken(
            TimeInterval(scrubber.value),
            of: duration
        )
    }
}

extension UILabel {
    fileprivate static func time(identifier: String) -> UILabel {
        UILabel().configure {
            $0.accessibilityIdentifier = identifier
            $0.font = .monospacedDigitSystemFont(
                ofSize: UIFont.preferredFont(forTextStyle: .subheadline).pointSize,
                weight: .regular
            )
            $0.textColor = .secondaryLabel
        }
    }
}

extension UIButton {
    fileprivate static func transport(symbol: String, identifier: String, label: String) -> UIButton
    {
        UIButton(configuration: .plain()).configure {
            $0.configuration?.image = UIImage(systemName: symbol)
            $0.configuration?.preferredSymbolConfigurationForImage = .init(
                pointSize: 28,
                weight: .medium
            )
            $0.accessibilityIdentifier = identifier
            $0.accessibilityLabel = label
        }
    }
}

extension UIFont {
    fileprivate func withTraits(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(traits) else { return self }
        return UIFont(descriptor: descriptor, size: 0)
    }
}
#endif
