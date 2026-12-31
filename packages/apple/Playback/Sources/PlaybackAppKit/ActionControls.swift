import AppKit

/// A button that runs a closure, so no target has to outlive it.
final class ActionButton: NSButton {
    private let run: @MainActor () -> Void

    /// A push button titled `title`.
    init(title: String, action: @escaping @MainActor () -> Void) {
        run = action
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .push
        target = self
        self.action = #selector(runAction)
    }

    /// A borderless button showing the SF Symbol `symbol` at `pointSize`, described to
    /// VoiceOver as `label`.
    init(
        symbol: String,
        label: String,
        pointSize: CGFloat,
        action: @escaping @MainActor () -> Void
    ) {
        run = action
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        symbolConfiguration = .init(pointSize: pointSize, weight: .regular)
        setSymbol(symbol, label: label)
        target = self
        self.action = #selector(runAction)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows the SF Symbol `symbol`, described to VoiceOver as `label`.
    func setSymbol(_ symbol: String, label: String) {
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        setAccessibilityLabel(label)
    }

    @objc private func runAction() {
        run()
    }
}

/// A slider that reports where the person lets go, and says whether they are dragging it, so
/// the value shown while they drag isn't overwritten.
final class ScrubberSlider: NSSlider {
    private let release: @MainActor (Double) -> Void
    private(set) var isTracking = false

    init(release: @escaping @MainActor (Double) -> Void) {
        self.release = release
        super.init(frame: .zero)
        isContinuous = false
        target = self
        action = #selector(released)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func mouseDown(with event: NSEvent) {
        isTracking = true
        // Tracks the drag until the mouse goes up, sending the action on the way out.
        super.mouseDown(with: event)
        isTracking = false
    }

    @objc private func released() {
        release(doubleValue)
    }
}

/// A menu item that runs a closure. Menus send actions on the main thread.
final class ActionMenuItem: NSMenuItem {
    private let run: @MainActor () -> Void

    init(title: String, action: @escaping @MainActor () -> Void) {
        run = action
        super.init(title: title, action: #selector(runAction), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @MainActor @objc private func runAction() {
        run()
    }
}
