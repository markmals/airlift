import Foundation
import RemoteDomain
import RemoteFeature
import RemoteTestSupport
import RemoteUIKit
import Testing
import UIKit

/// The Remote feature's UIKit adapter, wired to a real model on fake services in a window of the
/// host app's scene, and driven the way a person would.
@MainActor
@Suite("Remote UIKit adapter", .timeLimit(.minutes(1)))
final class RemoteUIKitTests {
    let keys = FakeKeyStore(Fixtures.key)
    let browser = FakeBrowser()
    let connector = FakeConnector()
    let sleeper = ManualSleeper()
    let suiteName = "RemoteUIKitTests-\(UUID().uuidString)"
    let model: RemoteModel
    let controller: RemoteViewController
    let window: UIWindow
    private let recorder = OutputRecorder()

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let sleeper = sleeper
        model = RemoteModel(
            keyStore: keys,
            browser: browser,
            connector: connector,
            defaults: defaults,
            sleep: { try await sleeper.sleep(for: $0) }
        )
        let recorder = recorder
        controller = RemoteViewController(model: model) { recorder.outputs.append($0) }
        let scenes = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }
        window = UIWindow(windowScene: try #require(scenes.first))
        window.rootViewController = controller
        window.makeKeyAndVisible()
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    func view<View: UIView>(_ identifier: String, as type: View.Type = UIView.self) throws -> View {
        controller.view.layoutIfNeeded()
        return try #require(controller.view.descendant(identifier) as? View)
    }

    /// What the remote is telling the person instead of showing controls, if anything.
    var explanation: UIContentUnavailableConfiguration? {
        guard let view = controller.view.descendant("remote.message") as? UIContentUnavailableView,
            !view.isHiddenInHierarchy
        else { return nil }
        return view.configuration as? UIContentUnavailableConfiguration
    }

    /// The text of what the remote is telling the person instead of showing controls.
    var message: String? { explanation?.text }

    /// Whether the person can reach the playback controls now.
    var showsControls: Bool {
        guard let playPause = controller.view.descendant("remote.playPause") as? UIButton,
            let scrubber = controller.view.descendant("remote.scrubber")
        else { return false }
        return playPause.isEnabled && !scrubber.isHiddenInHierarchy && explanation == nil
    }

    /// The Mac the remote says it controls.
    func shownMac() throws -> String? {
        try view("remote.switchMac", as: UIButton.self).configuration?.title
    }

    /// Connects the model to the studio Mac, which reports `playback`, and waits until the
    /// controller shows it.
    @discardableResult
    func connect(reporting playback: RemotePlayback) async -> FakeConnection {
        model.start()
        await wait { browser.activeBrowses == 1 }
        browser.emit(.found([Fixtures.studioAd]))
        await wait { connector.pendingAttempts(to: Fixtures.studioAd) == 1 }
        let connection = connector.accept(Fixtures.studioAd, as: Fixtures.studio)
        connection.report(playback)
        await wait { model.situation == .connected(Fixtures.studio, playback) }
        await settleViews()
        return connection
    }

    func settleViews() async {
        await settle()
        controller.view.layoutIfNeeded()
    }

    @Test("with a video ready, it shows the Mac, the title, the time, the length and the controls")
    func showsPlayback() async throws {
        await connect(reporting: Fixtures.paused(at: 724, duration: 3090))
        #expect(try shownMac() == "Studio")
        #expect(try view("remote.title", as: UILabel.self).text == "Dig - S01E02")
        #expect(try view("remote.time", as: UILabel.self).text == "12:04")
        #expect(try view("remote.duration", as: UILabel.self).text == "51:30")
        #expect(try view("remote.scrubber", as: UISlider.self).value == 724)
        #expect(showsControls)
    }

    @Test("play/pause pauses a playing video and plays a paused one")
    func playPause() async throws {
        let connection = await connect(reporting: Fixtures.playing())
        let playPause = try view("remote.playPause", as: UIButton.self)
        #expect(playPause.accessibilityLabel == "Pause")
        playPause.sendActions(for: .primaryActionTriggered)
        #expect(connection.sent == [.pause])

        connection.report(Fixtures.paused())
        await wait { playPause.accessibilityLabel == "Play" }
        #expect(playPause.accessibilityLabel == "Play")
        playPause.sendActions(for: .primaryActionTriggered)
        #expect(connection.sent == [.pause, .play])
    }

    @Test("the skip controls move 10 seconds back and forward")
    func skips() async throws {
        let connection = await connect(reporting: Fixtures.playing())
        try view("remote.skipBack", as: UIButton.self).sendActions(for: .primaryActionTriggered)
        try view("remote.skipForward", as: UIButton.self).sendActions(for: .primaryActionTriggered)
        #expect(connection.sent == [.skip(by: -10), .skip(by: 10)])
    }

    @Test("letting go of the scrubber moves the Mac's video to that time")
    func scrubs() async throws {
        let connection = await connect(reporting: Fixtures.paused(at: 724, duration: 3090))
        let scrubber = try view("remote.scrubber", as: UISlider.self)
        #expect(scrubber.maximumValue == 3090)
        scrubber.value = 600
        scrubber.sendActions(for: .valueChanged)
        #expect(connection.sent == [.seek(to: 600)])
    }

    @Test("VoiceOver reads the time and moves the scrubber 10 seconds at a time")
    func scrubberAccessibility() async throws {
        let connection = await connect(reporting: Fixtures.paused(at: 724, duration: 3090))
        let scrubber = try view("remote.scrubber", as: UISlider.self)
        #expect(scrubber.accessibilityValue?.contains("12:04") == true)
        #expect(scrubber.accessibilityValue?.contains("51:30") == true)
        scrubber.accessibilityIncrement()
        scrubber.accessibilityDecrement()
        #expect(connection.sent == [.seek(to: 734), .seek(to: 724)])
    }

    @Test("with nothing open on the Mac, it says so and offers no controls")
    func nothingOpen() async {
        let connection = await connect(reporting: .nothingOpen)
        #expect(message?.isEmpty == false)
        #expect(!showsControls)
        #expect(connection.sent.isEmpty)
    }

    @Test("a video getting ready, and one that failed, each say so without controls")
    func notReady() async {
        let connection = await connect(reporting: .preparing(title: "Dig - S01E02"))
        let preparing = message
        #expect(preparing?.isEmpty == false)
        #expect(!showsControls)

        connection.report(.failed(title: "Dig - S01E02", message: "The network is unavailable."))
        await wait { message != preparing }
        #expect(explanation?.secondaryText?.contains("The network is unavailable.") == true)
        #expect(!showsControls)
    }

    @Test("each thing that stands in the way tells the person something different")
    func problems() async {
        var messages: [String?] = []
        model.start()
        await wait { browser.activeBrowses == 1 }
        await settleViews()
        messages.append(message)  // searching

        browser.emit(.found([]))
        await wait { sleeper.pending.contains(RemoteModel.searchPatience) }
        sleeper.elapse(RemoteModel.searchPatience)
        await wait { model.situation == .noAirlift }
        await settleViews()
        messages.append(message)

        browser.emit(.found([Fixtures.strangerAd]))
        await wait { connector.pendingAttempts(to: Fixtures.strangerAd) == 1 }
        connector.fail(Fixtures.strangerAd, with: .unverified)
        await wait { model.situation == .unverifiedOnly }
        await settleViews()
        messages.append(message)

        browser.emit(.localNetworkDenied)
        await wait { model.situation == .localNetworkDenied }
        await settleViews()
        messages.append(message)

        browser.emit(.found([]))
        keys.current = nil
        await wait { sleeper.pending.contains(RemoteModel.retryInterval) }
        sleeper.elapse(RemoteModel.retryInterval)
        await wait { model.situation == .noKey }
        await settleViews()
        messages.append(message)

        #expect(messages.allSatisfy { $0?.isEmpty == false })
        #expect(Set(messages).count == messages.count)
        #expect(!showsControls)
    }

    @Test("when local network access is denied, the person can go to Settings")
    func openSettings() async throws {
        model.start()
        await wait { browser.activeBrowses == 1 }
        browser.emit(.localNetworkDenied)
        await wait { model.situation == .localNetworkDenied }
        await settleViews()
        let configuration = try #require(explanation)
        #expect(configuration.button.title?.isEmpty == false)
        // The message's button runs this action when the person taps it.
        let action = try #require(configuration.buttonProperties.primaryAction)
        UIButton(primaryAction: action).sendActions(for: .primaryActionTriggered)
        #expect(recorder.outputs == [.openSettings])
    }

    @Test("with several Macs, the person picks one from the list, and can switch later")
    func choosesMac() async throws {
        model.start()
        await wait { browser.activeBrowses == 1 }
        browser.emit(.found([Fixtures.studioAd, Fixtures.laptopAd]))
        await wait { connector.pendingAttempts(to: Fixtures.studioAd) == 1 }
        connector.accept(Fixtures.studioAd, as: Fixtures.studio).report(Fixtures.playing())
        await wait { connector.pendingAttempts(to: Fixtures.laptopAd) == 1 }
        connector.accept(Fixtures.laptopAd, as: Fixtures.laptop).report(.nothingOpen)
        await wait { model.macs.count == 2 }
        await settleViews()

        let list = try view("remote.macs", as: UITableView.self)
        list.layoutIfNeeded()
        let names = (0..<list.numberOfRows(inSection: 0)).map {
            list.cellForRow(at: IndexPath(row: $0, section: 0))?.contentConfiguration
                .flatMap { $0 as? UIListContentConfiguration }?.text
        }
        #expect(names == ["Laptop", "Studio"])
        list.delegate?.tableView?(list, didSelectRowAt: IndexPath(row: 1, section: 0))
        #expect(model.chosenMac == Fixtures.studio)
        await settleViews()
        #expect(try shownMac() == "Studio")
        #expect(showsControls)

        let switcher = try view("remote.switchMac", as: UIButton.self)
        #expect(switcher.isEnabled)
        #expect(switcher.menu?.children.map(\.title) == ["Laptop", "Studio"])
    }
}

/// Collects the controller's outputs on the main actor.
@MainActor
final class OutputRecorder {
    var outputs: [RemoteOutput] = []
}

extension UIView {
    /// The first view in this view's subtree with `identifier`.
    func descendant(_ identifier: String) -> UIView? {
        if accessibilityIdentifier == identifier { return self }
        for subview in subviews {
            if let match = subview.descendant(identifier) { return match }
        }
        return nil
    }

    /// Whether this view or one of its ancestors is hidden.
    var isHiddenInHierarchy: Bool {
        isHidden || (superview?.isHiddenInHierarchy ?? false)
    }
}
