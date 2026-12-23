#if os(iOS)
import UIKit

/// The playback position, in seconds. It seeks when the person lets go, reports the time under
/// the finger while they drag, and moves 10 seconds per VoiceOver adjustment.
final class ScrubberSlider: UISlider {
    /// How far one VoiceOver swipe moves, in seconds.
    static let accessibilityStep: TimeInterval = 10

    /// Called with the chosen time when the person lets go or adjusts with VoiceOver.
    var onSeek: (@MainActor (TimeInterval) -> Void)?
    /// Called with the time under the finger while the person drags.
    var onScrub: (@MainActor (TimeInterval) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isContinuous = false
        accessibilityIdentifier = "remote.scrubber"
        accessibilityLabel = "Playback Position"
        addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                onSeek?(TimeInterval(value))
            },
            for: .valueChanged
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let continues = super.continueTracking(touch, with: event)
        onScrub?(TimeInterval(value))
        return continues
    }

    override func accessibilityIncrement() {
        step(by: Self.accessibilityStep)
    }

    override func accessibilityDecrement() {
        step(by: -Self.accessibilityStep)
    }

    private func step(by seconds: TimeInterval) {
        let target = min(
            max(TimeInterval(minimumValue), TimeInterval(value) + seconds),
            TimeInterval(maximumValue)
        )
        value = Float(target)
        onSeek?(target)
    }
}
#endif
