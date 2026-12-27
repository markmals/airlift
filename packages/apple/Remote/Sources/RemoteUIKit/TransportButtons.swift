#if os(iOS)
import Configurable
import Layout
import UIKit

/// The round buttons under the panel: skip back 10 seconds, play or pause, and skip forward 10
/// seconds. They stay in place, and work only while a video is ready.
final class TransportButtons: UIView {
    let skipBack = UIButton.round(
        symbol: "gobackward.10",
        diameter: 80,
        identifier: "remote.skipBack",
        label: "Skip Back 10 Seconds"
    )
    let playPause = UIButton.round(
        symbol: "play",
        diameter: 104,
        identifier: "remote.playPause",
        label: "Play"
    )
    let skipForward = UIButton.round(
        symbol: "goforward.10",
        diameter: 80,
        identifier: "remote.skipForward",
        label: "Skip Forward 10 Seconds"
    )

    override init(frame: CGRect) {
        super.init(frame: frame)
        let row = LayoutStackView(
            axis: .horizontal,
            alignment: .center,
            distribution: .equalSpacing
        ) {
            skipBack
            playPause
            skipForward
        }
        addSubview(row)
        row.pin(to: self)
        row.layout { $0.heightAnchor == playPause.heightAnchor }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Lets the person use the buttons while a video is ready, and dims them otherwise.
    func showReady(_ isReady: Bool) {
        for button in [skipBack, playPause, skipForward] { button.isEnabled = isReady }
    }

    /// Shows whether the video plays: the middle button offers the opposite.
    func showPlaying(_ isPlaying: Bool) {
        playPause.configuration?.image = UIImage(systemName: isPlaying ? "pause" : "play")
        playPause.accessibilityLabel = isPlaying ? "Pause" : "Play"
    }
}

extension UIButton {
    /// A circular glass button showing `symbol`.
    fileprivate static func round(
        symbol: String,
        diameter: CGFloat,
        identifier: String,
        label: String
    ) -> UIButton {
        UIButton(configuration: .glass()).configure {
            $0.configuration?.image = UIImage(systemName: symbol)
            $0.configuration?.cornerStyle = .capsule
            $0.configuration?.baseForegroundColor = .label
            $0.configuration?.preferredSymbolConfigurationForImage = .init(
                pointSize: diameter * 0.3,
                weight: .light
            )
            $0.accessibilityIdentifier = identifier
            $0.accessibilityLabel = label
            $0.frame(diameter)
        }
    }
}
#endif
