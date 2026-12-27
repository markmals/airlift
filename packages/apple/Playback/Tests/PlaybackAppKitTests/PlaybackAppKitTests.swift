import AVKit
import AppKit
import PlaybackFeature
import PlaybackTestSupport
import Testing
import UniformTypeIdentifiers

@testable import PlaybackAppKit

/// The AppKit adapter's wiring to a real model, driven through its controls as a person would.
@MainActor
@Suite("Playback AppKit adapter", .timeLimit(.minutes(1)))
struct PlaybackAppKitTests {
    let publisher = ControlledPublisher()
    let model: PlaybackModel
    let controller: PlaybackViewController
    let window: NSWindow
    var outputs: [PlaybackOutput] { recorder.outputs }
    private let recorder = OutputRecorder()

    init() {
        // Controls send their actions through NSApp, which a test process doesn't create.
        _ = NSApplication.shared
        model = PlaybackModel(publisher: publisher)
        let recorder = recorder
        controller = PlaybackViewController(model: model) { recorder.outputs.append($0) }
        window = NSWindow(contentViewController: controller)
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
    }

    func view<View: NSView>(_ identifier: String, as type: View.Type) throws -> View {
        try #require(controller.view.descendant(identifier) as? View)
    }

    @Test("before a video opens, the empty state shows and its button asks to choose a video")
    func emptyState() async throws {
        let empty = try view("playback.empty", as: NSView.self)
        let player = try view("playback.player", as: AVPlayerView.self)
        await wait { player.isHidden }
        #expect(!empty.isHidden)
        #expect(player.isHidden)

        try view("playback.open", as: NSButton.self).performClick(nil)
        #expect(outputs == [.chooseVideo])
    }

    @Test("opening a video swaps the empty state for the model's player")
    func player() async throws {
        let empty = try view("playback.empty", as: NSView.self)
        let player = try view("playback.player", as: AVPlayerView.self)
        await wait { player.player === model.player }
        #expect(player.player === model.player)

        model.open(Clips.first)
        await wait { empty.isHidden }
        #expect(empty.isHidden)
        #expect(!player.isHidden)
    }

    @Test("a failure shows in the banner and detaches the player; the next open undoes both")
    func failure() async throws {
        let label = try view("playback.failure", as: NSTextField.self)
        let player = try view("playback.player", as: AVPlayerView.self)
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.fail(0, with: NetworkUnavailable())
        await wait { !label.isHiddenOrHasHiddenAncestor }
        #expect(label.stringValue == "The network is unavailable.")
        #expect(player.player == nil)

        model.open(Clips.second)
        await wait { label.isHiddenOrHasHiddenAncestor }
        #expect(label.isHiddenOrHasHiddenAncestor)
        #expect(player.player === model.player)
    }

    @Test("a dropped movie file opens; other files don't")
    func droppedFiles() throws {
        let movie = try temporaryFile(named: "clip.mp4")
        let text = try temporaryFile(named: "notes.txt")
        defer {
            try? FileManager.default.removeItem(at: movie)
            try? FileManager.default.removeItem(at: text)
        }
        let pasteboard = NSPasteboard(name: .init("airlift-tests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        pasteboard.clearContents()
        pasteboard.writeObjects([text as NSURL])
        #expect(DropTargetView.video(on: pasteboard) == nil)

        pasteboard.clearContents()
        pasteboard.writeObjects([text as NSURL, movie as NSURL])
        #expect(DropTargetView.video(on: pasteboard)?.lastPathComponent == movie.lastPathComponent)
    }

    private func temporaryFile(named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(component: "\(UUID().uuidString)-\(name)")
        try Data().write(to: url)
        return url
    }
}

@MainActor
private final class OutputRecorder {
    var outputs: [PlaybackOutput] = []
}

extension NSView {
    /// The first view in this hierarchy, this one included, with `identifier`.
    @MainActor
    fileprivate func descendant(_ identifier: String) -> NSView? {
        if accessibilityIdentifier() == identifier { return self }
        return subviews.lazy.compactMap { $0.descendant(identifier) }.first
    }
}
