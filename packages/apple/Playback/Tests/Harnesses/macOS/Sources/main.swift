import AppKit
import PlaybackAppKit
import PlaybackFeature

/// The harness's composition root. It chooses the fixture publisher and renderers explicitly;
/// nothing here falls back to, or ships with, the product's media server or DLNA search.
@MainActor
final class HarnessDelegate: NSObject, NSApplicationDelegate {
    private let publisher = FixturePublisher()
    private lazy var model = PlaybackModel(publisher: publisher, renderers: FixtureRenderers())
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        let content = PlaybackViewController(model: model) { [weak self] output in
            switch output {
            case .chooseVideo: self?.chooseVideo(nil)
            }
        }
        let window = NSWindow(contentViewController: content)
        window.addTitlebarAccessoryViewController(RendererAccessoryViewController(model: model))
        window.title = "Playback Harness"
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    @objc private func chooseVideo(_ sender: Any?) {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        let model = model
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { model.open(url) }
        }
    }

    /// Quit, File > Open…, and a Fixture menu that switches how the publisher answers.
    private func makeMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(
            withTitle: "Quit Playback Harness",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        let file = NSMenu(title: "File")
        file.addItem(withTitle: "Open…", action: #selector(chooseVideo(_:)), keyEquivalent: "o")
            .target = self
        let fixture = NSMenu(title: "Fixture")
        for behavior in FixturePublisher.Behavior.allCases {
            let item = fixture.addItem(
                withTitle: behavior.rawValue,
                action: #selector(chooseBehavior(_:)),
                keyEquivalent: ""
            )
            item.representedObject = behavior.rawValue
            item.target = self
        }
        let menu = NSMenu()
        for (title, submenu) in [("Playback Harness", app), ("File", file), ("Fixture", fixture)] {
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
        }
        return menu
    }

    @objc private func chooseBehavior(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
            let behavior = FixturePublisher.Behavior(rawValue: raw)
        {
            publisher.behavior = behavior
        }
    }
}

let delegate = HarnessDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
