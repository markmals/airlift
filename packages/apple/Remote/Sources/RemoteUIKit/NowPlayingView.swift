#if os(iOS)
import Configurable
import DesignSystem
import Layout
import UIKit

/// What fills the panel while a video is ready: its title in the middle, and the scrubber with
/// the position and length along the bottom. It shows what it is given; the view controller
/// wires the scrubber to the model.
final class NowPlayingView: UIView {
    let titleLabel = UILabel().configure {
        $0.accessibilityIdentifier = "remote.title"
        $0.font = .preferredFont(forTextStyle: .title2).withWeight(.bold)
        $0.adjustsFontForContentSizeCategory = true
        $0.textAlignment = .center
        $0.numberOfLines = 0
        $0.accessibilityTraits.insert(.header)
    }
    let scrubber = ScrubberSlider().configure {
        $0.minimumTrackTintColor = .label
        $0.maximumTrackTintColor = .tertiarySystemFill
    }
    let timeLabel = UILabel.time(identifier: "remote.time")
    let durationLabel = UILabel.time(identifier: "remote.duration")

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
        let stage = UILayoutGuide()
        addLayoutGuide(stage)
        addSubview(titleLabel)
        addSubview(timeline)
        stage.topAnchor.constraint(equalTo: topAnchor).isActive = true
        stage.bottomAnchor.constraint(equalTo: timeline.topAnchor).isActive = true
        titleLabel.layout {
            $0.centerYAnchor == stage.centerYAnchor
            $0.topAnchor >= stage.topAnchor + Spacing.relaxed
            $0.leadingAnchor == leadingAnchor + Spacing.relaxed
            $0.trailingAnchor == trailingAnchor - Spacing.relaxed
        }
        timeline.layout {
            $0.leadingAnchor == leadingAnchor + Spacing.relaxed
            $0.trailingAnchor == trailingAnchor - Spacing.relaxed
            $0.bottomAnchor == bottomAnchor - Spacing.relaxed
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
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
                weight: .medium
            )
            $0.textColor = .secondaryLabel
        }
    }
}
#endif
