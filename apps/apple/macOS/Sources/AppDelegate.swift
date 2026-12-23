import AppKit
import PlaybackServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The composition root: the media server's publisher behind the app's one window.
    let player = PlayerWindow(publisher: LocalNetworkPublisher())

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        player.show()
    }

    /// Videos opened from Finder: Open With, or a drop on the Dock icon.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let video = urls.first {
            player.model.open(video)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// File > Open…, reached through the responder chain.
    @objc func openDocument(_ sender: Any?) {
        player.chooseVideo()
    }
}
