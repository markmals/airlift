import SwiftUI

@main
struct AirliftApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        Window("Airlift", id: "player") {
            PlayerScreen(playback: appDelegate.playback)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open…") { appDelegate.playback.isChoosingFile = true }
                    .keyboardShortcut("o")
            }
        }
    }
}
