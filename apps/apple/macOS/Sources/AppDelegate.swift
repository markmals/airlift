import AppKit
import PlaybackServices
import RemoteServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The composition root: the media server's publisher and the DLNA renderers on the network
    /// behind the app's one window, and the remote's control server wired to that window's model.
    let player = PlayerWindow(publisher: LocalNetworkPublisher(), renderers: DLNARenderers())
    private lazy var remote = RemoteWiring(
        model: player.model,
        server: RemoteControlServer(
            keyStore: KeychainRemoteKeyStore(bundle: .main),
            identity: RemoteWiring.identity()
        )
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        player.show()
        // Look for TVs now, so the TV menu lists them the first time it opens.
        player.model.findRenderers()
        remote.start()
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

    /// A TV playing the video would keep playing after Airlift quits, so quitting waits for it to
    /// be told to stop.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await player.model.stopRenderer(within: .seconds(2))
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// File > Open…, reached through the responder chain.
    @objc func openDocument(_ sender: Any?) {
        player.chooseVideo()
    }
}
