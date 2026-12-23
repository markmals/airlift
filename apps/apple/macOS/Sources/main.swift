import AppKit

// AppKit owns the application lifecycle. There is no main storyboard or nib: the delegate builds
// the menu bar and the window in code.
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
