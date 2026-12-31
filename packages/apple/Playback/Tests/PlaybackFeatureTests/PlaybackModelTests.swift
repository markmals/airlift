import AVFoundation
import Foundation
import PlaybackDomain
import PlaybackFeature
import PlaybackTestSupport
import Testing

@MainActor
@Suite("Playback model", .timeLimit(.minutes(1)))
struct PlaybackModelTests {
    let publisher = ControlledPublisher()
    let model: PlaybackModel

    init() {
        model = PlaybackModel(publisher: publisher, renderers: FakeRenderers())
    }

    /// The URL the player is loading, if any.
    var playing: URL? {
        (model.player.currentItem?.asset as? AVURLAsset)?.url
    }

    @Test("opening a video publishes it, then plays the published URL instead of the file")
    func open() async {
        #expect(model.status == .idle)
        model.open(Clips.first)
        #expect(model.title == "Dig - S01E01")
        #expect(model.status == .publishing)
        await wait { publisher.requests == [Clips.first] }

        publisher.respond(to: 0, with: Clips.published("first"))
        await wait { model.status == .ready }
        #expect(model.status == .ready)
        #expect(playing == Clips.published("first"))
    }

    @Test("opening another video withdraws the URL the previous one was published at")
    func replace() async {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: Clips.published("first"))
        await wait { model.status == .ready }

        model.open(Clips.second)
        #expect(model.title == "Dig - S01E02")
        #expect(model.player.currentItem == nil)
        await wait { publisher.requests.count == 2 }
        publisher.respond(to: 1, with: Clips.published("second"))
        await wait { playing == Clips.published("second") }
        #expect(publisher.withdrawn == [Clips.published("first")])
    }

    @Test("a superseded open never plays, and withdraws the URL it published")
    func superseded() async throws {
        model.open(Clips.first)
        model.open(Clips.second)
        await wait { publisher.requests.count == 2 }
        // Both publishes start at once, in either order.
        let first = try #require(publisher.requests.firstIndex(of: Clips.first))
        let second = try #require(publisher.requests.firstIndex(of: Clips.second))

        publisher.respond(to: second, with: Clips.published("second"))
        await wait { model.status == .ready }
        publisher.respond(to: first, with: Clips.published("first"))
        await wait { publisher.withdrawn == [Clips.published("first")] }
        #expect(publisher.withdrawn == [Clips.published("first")])
        #expect(playing == Clips.published("second"))
        #expect(model.title == "Dig - S01E02")
    }

    @Test("a failed publish says why and keeps the video open")
    func publishFailure() async {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.fail(0, with: NetworkUnavailable())
        await wait { model.failureMessage != nil }
        #expect(model.failureMessage == "The network is unavailable.")
        #expect(model.title == "Dig - S01E01")
        #expect(model.player.currentItem == nil)
    }

    @Test("a published URL the player can't load reports the failure")
    func playbackFailure() async {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: URL(fileURLWithPath: "/nonexistent/clip.mp4"))
        await wait { model.failureMessage != nil }
        #expect(model.failureMessage != nil)
        #expect(model.transport == nil)
    }

    @Test("playback failing partway reports the failure, even once the player has dropped the item")
    func failurePartway() async throws {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: Clips.published("first"))
        await wait { model.status == .ready }
        let item = try #require(model.player.currentItem)

        // What AVPlayer does when an AirPlay receiver gives up on the video: it posts the
        // failure, then drops the item before the failure reaches the model.
        let error = NSError(
            domain: AVFoundationErrorDomain,
            code: AVError.Code.unknown.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "The operation couldn't be completed."]
        )
        NotificationCenter.default.post(
            name: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: item,
            userInfo: [AVPlayerItemFailedToPlayToEndTimeErrorKey: error]
        )
        model.player.replaceCurrentItem(with: nil)

        await wait { model.failureMessage != nil }
        #expect(model.failureMessage == "The operation couldn't be completed.")
        #expect(model.transport == nil)
    }
}
