import AppKit

/// Owns the playback model so files opened from Finder (Open With, or a drop on the Dock icon)
/// reach the same player as the window.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let playback = PlaybackModel()

    func application(_ application: NSApplication, open urls: [URL]) {
        if let fileURL = urls.first {
            playback.open(fileURL)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
