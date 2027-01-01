import AppKit
import Configurable
import DesignSystem
import Layout

/// What the window shows before a video opens: what Airlift does, and a button to choose a
/// video.
final class EmptyStateView: NSView {
    let button: NSButton

    init(chooseVideo: @escaping @MainActor () -> Void) {
        button = ActionButton(title: "Open Video…", action: chooseVideo).configure {
            $0.setAccessibilityIdentifier("playback.open")
        }
        super.init(frame: .zero)
        setAccessibilityIdentifier("playback.empty")

        let symbol = NSImageView().configure {
            $0.image = NSImage(systemSymbolName: "airplay.video", accessibilityDescription: nil)
            $0.symbolConfiguration = .init(pointSize: 44, weight: .regular)
            $0.contentTintColor = .tertiaryLabelColor
        }
        let title = NSTextField(labelWithString: "Open a Video").configure {
            $0.font = .preferredFont(forTextStyle: .title2).bold
        }
        let description = NSTextField(
            wrappingLabelWithString: """
                Drop a video here or choose File > Open. Airlift serves it over your network, so \
                AirPlay TVs that won’t take a file from your Mac can play it.
                """
        ).configure {
            $0.alignment = .center
            $0.textColor = .secondaryLabelColor
            $0.preferredMaxLayoutWidth = 360
        }
        let stack = NSStackView(
            orientation: .vertical,
            alignment: .centerX,
            spacing: Spacing.standard
        ) {
            symbol
            title
            description
            button
        }
        stack.setCustomSpacing(Spacing.relaxed, after: symbol)
        stack.setCustomSpacing(Spacing.relaxed, after: description)
        addSubview(stack)
        stack.layout {
            $0.centerXAnchor == centerXAnchor
            $0.centerYAnchor == centerYAnchor
            $0.leadingAnchor >= leadingAnchor + Spacing.relaxed
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

extension NSFont {
    var bold: NSFont {
        NSFontManager.shared.convert(self, toHaveTrait: .boldFontMask)
    }
}
