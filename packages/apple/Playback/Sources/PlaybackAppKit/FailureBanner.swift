import AppKit
import Configurable
import DesignSystem
import Layout

/// A line of glass over the bottom of the window that says what went wrong; hidden without a
/// message.
final class FailureBanner: NSGlassEffectView {
    let label = NSTextField(wrappingLabelWithString: "").configure {
        $0.setAccessibilityIdentifier("playback.failure")
        $0.alignment = .center
    }

    var message: String? {
        didSet {
            label.stringValue = message ?? ""
            isHidden = message == nil
        }
    }

    init() {
        super.init(frame: .zero)
        cornerRadius = 16
        isHidden = true
        let content = NSView()
        content.addSubview(label)
        label.pin(
            to: content,
            insets: .init(
                top: Spacing.standard,
                leading: 14,
                bottom: Spacing.standard,
                trailing: 14
            )
        )
        contentView = content
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
