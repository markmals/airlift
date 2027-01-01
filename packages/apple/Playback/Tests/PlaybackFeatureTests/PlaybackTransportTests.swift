import AVFoundation
import Foundation
import PlaybackDomain
import PlaybackFeature
import PlaybackTestSupport
import Testing

/// The model's transport, driven with a real video so the player loads a duration and seeks.
@MainActor
@Suite("Playback model transport", .timeLimit(.minutes(1)))
struct PlaybackTransportTests {
    let publisher = ControlledPublisher()
    let model: PlaybackModel

    init() {
        model = PlaybackModel(publisher: publisher, renderers: FakeRenderers())
    }

    /// Opens the fixture video and waits until the player knows its duration.
    func openVideo() async throws {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: try await VideoFixture.file())
        await wait { model.transport?.duration != nil }
        try #require(model.transport?.duration != nil)
    }

    /// Opens the fixture video and pauses it, so its time stays put.
    func openPausedVideo() async throws {
        try await openVideo()
        model.pause()
        await wait { model.transport?.isPlaying == false }
        try #require(model.transport?.isPlaying == false)
    }

    /// Whether `time` is within a tenth of a second of `expected`.
    func near(_ time: TimeInterval?, _ expected: TimeInterval) -> Bool {
        time.map { abs($0 - expected) < 0.1 } ?? false
    }

    @Test("there is no transport until the video is ready, nor while another one opens")
    func readiness() async throws {
        #expect(model.transport == nil)
        model.open(Clips.first)
        #expect(model.transport == nil)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: try await VideoFixture.file())
        await wait { model.transport != nil }
        #expect(model.status == .ready)
        #expect(model.transport != nil)

        model.open(Clips.second)
        #expect(model.transport == nil)
        // The replaced video's player changes must not bring its transport back.
        await settle()
        #expect(model.transport == nil)
    }

    @Test("the transport learns the video's duration once the player loads it")
    func duration() async throws {
        try await openVideo()
        #expect(near(model.transport?.duration, VideoFixture.duration))
    }

    @Test("pausing and playing change whether the transport is playing")
    func playPause() async throws {
        try await openVideo()
        #expect(model.transport?.isPlaying == true)

        model.pause()
        await wait { model.transport?.isPlaying == false }
        #expect(model.transport?.isPlaying == false)
        #expect(model.transport?.rate == 0)

        model.play()
        await wait { model.transport?.isPlaying == true }
        #expect(model.transport?.isPlaying == true)
    }

    @Test("the transport stays put while the video plays; the current time moves")
    func noTicks() async throws {
        try await openVideo()
        await wait { (model.transport?.rate ?? 0) > 0 }
        // Changes from starting to play reach the model a main-actor turn later; on a busy
        // machine some arrive after playback is already under way.
        await settle()
        let playing = try #require(model.transport)
        #expect(playing.rate == 1)

        let start = model.currentTime
        try await Task.sleep(for: .milliseconds(400))
        #expect(model.transport == playing)
        #expect(model.currentTime > start + 0.2)
    }

    @Test("seeking moves the current time and the transport's position")
    func seek() async throws {
        try await openPausedVideo()
        model.seek(to: 12)
        await wait { near(model.currentTime, 12) && near(model.transport?.position, 12) }
        #expect(near(model.currentTime, 12))
        #expect(near(model.transport?.position, 12))
    }

    @Test("seeking past the end stops at the end")
    func seekPastEnd() async throws {
        try await openPausedVideo()
        model.seek(to: 100)
        let end = VideoFixture.duration
        await wait { near(model.currentTime, end) && near(model.transport?.position, end) }
        #expect(near(model.currentTime, end))
        #expect(near(model.transport?.position, end))
    }

    @Test("skipping back near the start stops at the start")
    func skipBeforeStart() async throws {
        try await openPausedVideo()
        model.seek(to: 3)
        await wait { near(model.transport?.position, 3) }
        model.skip(by: -10)
        await wait { near(model.currentTime, 0) && near(model.transport?.position, 0) }
        #expect(near(model.currentTime, 0))
        #expect(near(model.transport?.position, 0))
    }

    @Test("two quick skips add up, even when the first hasn't landed")
    func quickSkips() async throws {
        try await openPausedVideo()
        model.seek(to: 5)
        await wait { near(model.transport?.position, 5) }
        model.skip(by: 10)
        model.skip(by: 10)
        await wait { near(model.currentTime, 25) && near(model.transport?.position, 25) }
        #expect(near(model.currentTime, 25))
        #expect(near(model.transport?.position, 25))
    }

    @Test("with nothing open, the transport operations do nothing")
    func nothingOpen() async {
        model.play()
        model.seek(to: 10)
        model.skip(by: 10)
        model.pause()
        model.play()
        await settle()
        #expect(model.transport == nil)
        #expect(model.currentTime == 0)
        #expect(model.player.rate == 0)
        #expect(model.player.currentItem == nil)
    }
}
