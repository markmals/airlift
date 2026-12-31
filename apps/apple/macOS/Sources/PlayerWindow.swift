import AppKit
import PlaybackAppKit
import PlaybackFeature
import UIObservationBinding

/// The app's one window: the Playback feature, titled after the open video, with its TV menu in
/// the title bar.
@MainActor
final class PlayerWindow: NSObject {
    let model: PlaybackModel
    let window: NSWindow

    init(publisher: any MediaPublisher, renderers: any MediaRenderers) {
        model = PlaybackModel(publisher: publisher, renderers: renderers)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 896, height: 504),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.contentViewController = PlaybackViewController(model: model) { [weak self] output in
            self?.resolve(output)
        }
        window.addTitlebarAccessoryViewController(RendererAccessoryViewController(model: model))
        window.contentMinSize = NSSize(width: 640, height: 360)
        window.isReleasedWhenClosed = false
        let model = model
        window.bind(\.title, to: model.title ?? "Airlift")
        window.center()
        window.setFrameAutosaveName("Player")
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
    }

    /// Resolves the feature's requests with native panels.
    func resolve(_ output: PlaybackOutput) {
        switch output {
        case .chooseVideo: chooseVideo()
        }
    }

    /// Asks for a video in the system's open panel, attached to the window. In the App Sandbox,
    /// the panel's choice is also what grants Airlift read access to the file.
    func chooseVideo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        let model = model
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let video = panel.url { model.open(video) }
        }
    }
}
