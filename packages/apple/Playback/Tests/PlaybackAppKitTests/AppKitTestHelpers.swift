import AppKit

extension NSView {
    /// The first view in this hierarchy, this one included, with `identifier`.
    @MainActor
    func descendant(_ identifier: String) -> NSView? {
        if accessibilityIdentifier() == identifier { return self }
        return subviews.lazy.compactMap { $0.descendant(identifier) }.first
    }
}

extension NSControl {
    /// Sends the control's action as a click does. `performClick(_:)` would also run a nested
    /// event loop for the highlight, which can leave a run-loop stop pending that later stops
    /// the test process's main run loop and ends the run partway, reporting success.
    @MainActor
    func click() {
        sendAction(action, to: target)
    }
}
