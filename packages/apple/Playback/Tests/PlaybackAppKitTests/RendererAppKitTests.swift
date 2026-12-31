import AVKit
import AppKit
import PlaybackDomain
import PlaybackFeature
import PlaybackTestSupport
import Testing

@testable import PlaybackAppKit

/// The title bar's TV menu and the TV's controls, wired to a real model and driven as a person
/// would.
@MainActor
@Suite("Playback AppKit adapter on a TV", .timeLimit(.minutes(1)))
struct RendererAppKitTests {
    let publisher = ControlledPublisher()
    let renderers = FakeRenderers()
    let model: PlaybackModel
    let controller: PlaybackViewController
    let picker: RendererPicker
    let window: NSWindow
    let tv = FakeRenderers.livingRoom

    init() {
        // Controls send their actions through NSApp, which a test process doesn't create.
        _ = NSApplication.shared
        model = PlaybackModel(
            publisher: publisher,
            renderers: renderers,
            pollingRenderersEvery: .milliseconds(20)
        )
        controller = PlaybackViewController(model: model) { _ in }
        window = NSWindow(contentViewController: controller)
        window.isReleasedWhenClosed = false
        let accessory = RendererAccessoryViewController(model: model)
        window.addTitlebarAccessoryViewController(accessory)
        picker = accessory.view as! RendererPicker
        window.orderFront(nil)
    }

    func view<View: NSView>(_ identifier: String, as type: View.Type) throws -> View {
        try #require(controller.view.descendant(identifier) as? View)
    }

    var menu: NSMenu { picker.button.menu! }

    /// The TV menu's item for `destination`, once it lists it.
    func menuItem(for destination: PlaybackDestination) async throws -> NSMenuItem {
        let identifier = RendererPicker.identifier(for: destination)
        await wait { menu.items.contains { $0.identifier?.rawValue == identifier } }
        return try #require(menu.items.first { $0.identifier?.rawValue == identifier })
    }

    /// Opens the menu, as clicking the button would, and chooses `destination` in it once it is
    /// enabled. The menu is rebuilt whenever the model changes, so the item is found afresh
    /// right before choosing it.
    func choose(_ destination: PlaybackDestination) async throws {
        menu.delegate?.menuWillOpen?(menu)
        let identifier = RendererPicker.identifier(for: destination)
        await wait {
            menu.items.contains { $0.identifier?.rawValue == identifier && $0.isEnabled }
        }
        let index = menu.items.firstIndex {
            $0.identifier?.rawValue == identifier && $0.isEnabled
        }
        menu.performActionForItem(at: try #require(index))
    }

    /// Opens the fixture video paused, so the TV starts paused too.
    func openPausedVideo() async throws {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: try await VideoFixture.file())
        await wait { model.transport?.duration != nil }
        model.pause()
        await wait { model.transport?.isPlaying == false }
        try #require(model.transport?.isPlaying == false)
    }

    @Test("the TV menu lists the TVs it finds, checking this Mac while the video plays here")
    func menuLists() async throws {
        menu.delegate?.menuWillOpen?(menu)
        let livingRoom = try await menuItem(for: .renderer(tv))
        let mac = try await menuItem(for: .mac)
        #expect(livingRoom.title == "Living Room TV")
        #expect(mac.state == .on)
        #expect(livingRoom.state == .off)
        #expect(!livingRoom.isEnabled)
        #expect(renderers.searches == 1)
    }

    @Test("the TV menu says when it finds no TVs, and why a search failed")
    func menuNotes() async throws {
        renderers.failSearches(with: RendererUnavailable())
        menu.delegate?.menuWillOpen?(menu)
        await wait { menu.items.contains { $0.title == "The TV didn’t answer." } }
        #expect(menu.items.contains { $0.title == "The TV didn’t answer." && !$0.isEnabled })
    }

    @Test("choosing a TV plays the video there and shows the TV's controls instead of the player")
    func chooseTV() async throws {
        try await openPausedVideo()
        let player = try view("playback.player", as: AVPlayerView.self)
        let tvView = try view("playback.renderer", as: NSView.self)
        let status = try view("playback.renderer.status", as: NSTextField.self)

        try await choose(.renderer(tv))
        await wait { status.stringValue == "Playing on Living Room TV" }
        #expect(status.stringValue == "Playing on Living Room TV")
        #expect(player.isHidden)
        #expect(!tvView.isHidden)
        #expect(try await menuItem(for: .renderer(tv)).state == .on)
        #expect(
            renderers.commands.first
                == .load(try await VideoFixture.file(), title: "Dig - S01E01", on: tv.id)
        )
    }

    @Test("the TV's controls play, pause and skip on the TV")
    func tvControls() async throws {
        try await openPausedVideo()
        try await choose(.renderer(tv))
        let playPause = try view("playback.renderer.playPause", as: NSButton.self)
        let status = try view("playback.renderer.status", as: NSTextField.self)
        await wait { status.stringValue.hasPrefix("Playing on") && playPause.isEnabled }

        playPause.click()
        await wait { model.transport?.isPlaying == true }
        #expect(renderers.commands.last == .play(on: tv.id))
        #expect(playPause.accessibilityLabel() == "Pause")

        // The TV plays meanwhile, so the skip lands a moment past 10 seconds.
        try view("playback.renderer.skipForward", as: NSButton.self).click()
        await wait { lastSeek != nil }
        #expect(lastSeek.map { abs($0 - 10) < 0.5 } == true)

        playPause.click()
        await wait { model.transport?.isPlaying == false }
        #expect(renderers.commands.last == .pause(on: tv.id))
    }

    /// The time the TV was last told to seek to, if the last command was a seek.
    var lastSeek: TimeInterval? {
        if case .seek(let time, _) = renderers.commands.last { time } else { nil }
    }

    @Test("Play on This Mac brings the video back to the player")
    func backToMac() async throws {
        try await openPausedVideo()
        try await choose(.renderer(tv))
        let player = try view("playback.player", as: AVPlayerView.self)
        let playOnMac = try view("playback.renderer.mac", as: NSButton.self)
        await wait { model.transport != nil }

        playOnMac.click()
        await wait { !player.isHidden }
        #expect(model.destination == .mac)
        #expect(!player.isHidden)
        await wait { renderers.commands.last == .stop(on: tv.id) }
        #expect(renderers.commands.last == .stop(on: tv.id))
    }
}
