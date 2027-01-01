import AVFoundation
import Foundation
import PlaybackDomain
import PlaybackFeature
import PlaybackTestSupport
import Testing

/// Playing the open video on a DLNA renderer: handing it over, mirroring it, driving it, and
/// coming back to the Mac. The Mac's player loads a real video, so its time can be checked when
/// playback returns.
@MainActor
@Suite("Playback on a renderer", .timeLimit(.minutes(1)))
struct PlaybackRendererTests {
    let publisher = ControlledPublisher()
    let renderers = FakeRenderers()
    let model: PlaybackModel
    let tv = FakeRenderers.livingRoom

    init() {
        model = PlaybackModel(
            publisher: publisher,
            renderers: renderers,
            pollingRenderersEvery: .milliseconds(20)
        )
    }

    /// Opens the fixture video, waits until the player knows its duration, and returns the URL
    /// it was published at.
    @discardableResult
    func openVideo() async throws -> URL {
        let published = try await VideoFixture.file()
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: published)
        await wait { model.transport?.duration != nil }
        try #require(model.transport?.duration != nil)
        return published
    }

    /// Opens the fixture video paused at `time`.
    @discardableResult
    func openPausedVideo(at time: TimeInterval) async throws -> URL {
        let published = try await openVideo()
        model.pause()
        model.seek(to: time)
        await wait { model.transport?.isPlaying == false && near(model.currentTime, time) }
        try #require(near(model.transport?.position, time))
        return published
    }

    /// Hands the open video to the living room TV and waits until the model mirrors it.
    func playOnTV() async throws {
        model.play(on: .renderer(tv))
        await wait { model.transport != nil }
        try #require(model.transport != nil)
    }

    /// Whether `time` is within a tenth of a second of `expected`.
    func near(_ time: TimeInterval?, _ expected: TimeInterval) -> Bool {
        time.map { abs($0 - expected) < 0.1 } ?? false
    }

    @Test("searching lists the renderers on the network")
    func search() async {
        #expect(model.renderers.isEmpty)
        model.findRenderers()
        #expect(model.isSearchingForRenderers)
        await wait { !model.isSearchingForRenderers }
        #expect(model.renderers == [FakeRenderers.livingRoom, FakeRenderers.bedroom])
        #expect(model.rendererSearchFailure == nil)
    }

    @Test("a failed search says why and keeps the renderers already found")
    func failedSearch() async {
        model.findRenderers()
        await wait { model.renderers.count == 2 }
        renderers.failSearches(with: RendererUnavailable())
        model.findRenderers()
        await wait { !model.isSearchingForRenderers }
        #expect(model.rendererSearchFailure == "The TV didn’t answer.")
        #expect(model.renderers.count == 2)
    }

    @Test("a playing video moves to the renderer at the Mac's time and pauses the Mac")
    func handOverPlaying() async throws {
        let published = try await openPausedVideo(at: 12)
        model.play()
        try await playOnTV()

        #expect(model.destination == .renderer(tv))
        #expect(
            renderers.commands == [
                .load(published, title: "Dig - S01E01", on: tv.id),
                .play(on: tv.id),
                .seek(renderers.commands.seekTime ?? -1, on: tv.id),
            ]
        )
        #expect(near(renderers.commands.seekTime, 12))
        #expect(model.transport?.isPlaying == true)
        #expect(model.transport?.duration == FakeRenderers.duration)
        #expect(model.player.rate == 0)
    }

    @Test("a paused video starts paused on the renderer")
    func handOverPaused() async throws {
        try await openPausedVideo(at: 8)
        try await playOnTV()
        #expect(renderers.commands.last == .pause(on: tv.id))
        #expect(model.transport?.isPlaying == false)
        #expect(near(model.currentTime, 8))
    }

    @Test("a video at its start is handed over without a seek")
    func handOverAtStart() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        #expect(!renderers.commands.contains { if case .seek = $0 { true } else { false } })
    }

    @Test("play, pause and seek go to the renderer, and its transport comes back")
    func transportOperations() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()

        model.play()
        await wait { model.transport?.isPlaying == true }
        #expect(renderers.commands.last == .play(on: tv.id))
        #expect(model.transport?.rate == 1)

        model.pause()
        await wait { model.transport?.isPlaying == false }
        #expect(renderers.commands.last == .pause(on: tv.id))

        model.seek(to: 300)
        await wait { near(model.transport?.position, 300) }
        #expect(renderers.commands.last == .seek(300, on: tv.id))
        #expect(near(model.currentTime, 300))
        #expect(model.player.rate == 0)
    }

    @Test("two quick skips on the renderer add up, even before the first lands")
    func quickSkips() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        model.seek(to: 100)
        model.skip(by: 10)
        model.skip(by: 10)
        #expect(near(model.currentTime, 120))
        await wait { near(model.transport?.position, 120) }
        #expect(
            renderers.commands.suffix(3) == [
                .seek(100, on: tv.id), .seek(110, on: tv.id), .seek(120, on: tv.id),
            ]
        )
    }

    @Test("seeking past the renderer's end stops at the end")
    func seekPastEnd() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        model.seek(to: 10_000)
        await wait { near(model.transport?.position, FakeRenderers.duration) }
        #expect(renderers.commands.last == .seek(FakeRenderers.duration, on: tv.id))
    }

    @Test("changes made with the TV's own remote show in the transport")
    func renderersOwnRemote() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()

        renderers.update {
            $0.activity = .playing
            $0.position = 42
        }
        await wait { model.transport?.isPlaying == true && near(model.transport?.position, 42) }
        #expect(model.transport?.isPlaying == true)
        #expect(near(model.transport?.position, 42))
    }

    @Test("time passing on the renderer doesn't change the transport")
    func noTicks() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        model.play()
        await wait { model.transport?.isPlaying == true }
        let playing = try #require(model.transport)

        // A second of playback, as the renderer would report it a second later.
        try await Task.sleep(for: .seconds(1))
        renderers.update { $0.position = (playing.position) + 1 }
        await settle()
        #expect(model.transport == playing)
        #expect(model.currentTime > playing.position + 0.5)
    }

    @Test("playing on this Mac again stops the renderer and resumes at its time")
    func backToMac() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        model.seek(to: 20)
        await wait { near(model.transport?.position, 20) }

        model.play(on: .mac)
        #expect(model.destination == .mac)
        await wait { renderers.commands.last == .stop(on: tv.id) }
        #expect(renderers.commands.last == .stop(on: tv.id))
        await wait { near(model.currentTime, 20) && near(model.transport?.position, 20) }
        #expect(near(model.transport?.position, 20))
        #expect(model.transport?.isPlaying == false)
    }

    @Test("quitting stops the renderer before it returns")
    func stopForQuitting() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        model.play()
        renderers.delay(.stop, by: .milliseconds(200))

        await model.stopRenderer(within: .seconds(5))
        #expect(renderers.commands.last == .stop(on: tv.id))
        #expect(renderers.reported.activity == .stopped)
        #expect(model.destination == .mac)
        #expect(model.player.rate == 0)
    }

    @Test("quitting right after coming back to the Mac waits for that stop")
    func quitAfterReturning() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.delay(.stop, by: .milliseconds(200))
        model.play(on: .mac)

        await model.stopRenderer(within: .seconds(5))
        #expect(renderers.commands.last == .stop(on: tv.id))
    }

    @Test("quitting waits no longer than its limit for a renderer that doesn't answer")
    func quitWithSilentRenderer() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.delay(.stop, by: .seconds(30))

        let started = ContinuousClock.now
        await model.stopRenderer(within: .milliseconds(100))
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test("a renderer that won't load the video sends playback back to the Mac and says why")
    func refusedLoad() async throws {
        try await openPausedVideo(at: 5)
        renderers.refuse(.load, with: RendererUnavailable())
        model.play(on: .renderer(tv))
        await wait { model.destination == .mac }
        #expect(model.destination == .mac)
        #expect(model.failureMessage == "The TV didn’t answer.")
        #expect(model.status == .ready)
        #expect(near(model.transport?.position, 5))
        // Nothing of Airlift's reached the TV, so whatever it was playing is left alone.
        #expect(!renderers.commands.contains(.stop(on: tv.id)))
    }

    @Test("choosing a renderer again right after leaving it waits for its stop")
    func stopBeforeReturning() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.delay(.stop, by: .milliseconds(300))
        model.play(on: .mac)
        try await playOnTV()

        let commands = renderers.commands
        let stop = try #require(commands.lastIndex(of: .stop(on: tv.id)))
        let load = try #require(commands.lastIndex { if case .load = $0 { true } else { false } })
        #expect(stop < load)
        #expect(renderers.reported.activity == .paused)
    }

    @Test("switching renderers while the first is still starting keeps a paused video paused")
    func switchWhileConnecting() async throws {
        let bedroom = FakeRenderers.bedroom
        try await openPausedVideo(at: 0)
        renderers.delay(.play, by: .milliseconds(300))
        model.play(on: .renderer(tv))
        model.play(on: .renderer(bedroom))
        await wait { model.transport != nil }
        #expect(model.destination == .renderer(bedroom))
        #expect(model.transport?.isPlaying == false)
        #expect(renderers.commands.last == .pause(on: bedroom.id))
    }

    @Test("coming back to the Mac while a renderer is still starting keeps a playing video playing")
    func backWhileConnecting() async throws {
        try await openPausedVideo(at: 0)
        model.play()
        await wait { model.transport?.isPlaying == true }
        renderers.delay(.play, by: .milliseconds(300))
        model.play(on: .renderer(tv))
        model.play(on: .mac)
        await wait { model.player.rate != 0 }
        #expect(model.destination == .mac)
        #expect(model.player.rate != 0)
    }

    @Test("a Mac player that failed while the renderer played reports the failure on return")
    func macFailedMeanwhile() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        // What the player does with an item that fails partway: it drops it.
        model.player.replaceCurrentItem(with: nil)
        model.play(on: .mac)
        #expect(model.failureMessage == "The video couldn’t be played.")
        #expect(model.transport == nil)
    }

    @Test("a renderer that stops answering sends playback back to the Mac and says why")
    func lostRenderer() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.becomeUnreachable()
        await wait { model.destination == .mac }
        #expect(model.destination == .mac)
        #expect(model.failureMessage?.contains(tv.name) == true)
        #expect(model.transport?.isPlaying == false)
    }

    @Test("a renderer letting go of the video sends playback back to the Mac without a message")
    func rendererLetGo() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.update {
            $0.activity = .paused
            $0.position = 30
        }
        await wait { near(model.transport?.position, 30) }
        renderers.update {
            $0 = RendererState(activity: .noMedia, media: nil, position: nil, duration: nil)
        }

        await wait { model.destination == .mac }
        #expect(model.destination == .mac)
        #expect(model.failureMessage == nil)
        await wait { near(model.currentTime, 30) }
        #expect(near(model.currentTime, 30))
        #expect(!renderers.commands.contains(.stop(on: tv.id)))
    }

    @Test("a renderer playing someone else's media sends playback back to the Mac")
    func rendererTakenOver() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.update { $0.media = URL(string: "http://192.0.2.9/other.mp4") }
        await wait { model.destination == .mac }
        #expect(model.destination == .mac)
    }

    @Test("a refused command says why and keeps playing on the renderer")
    func refusedCommand() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.refuse(.pause, with: RendererUnavailable())
        model.play()
        await wait { model.transport?.isPlaying == true }
        model.pause()
        await wait { model.failureMessage != nil }
        #expect(model.failureMessage == "The TV didn’t answer.")
        #expect(model.destination == .renderer(tv))
        #expect(model.transport?.isPlaying == true)
    }

    @Test("a renderer paused just before a seek still gets the paused seek")
    func pauseThenSeek() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        model.play()
        await wait { model.transport?.isPlaying == true }
        renderers.refuseSeekingWhilePaused()
        model.pause()
        model.seek(to: 50)
        await wait {
            near(model.transport?.position, 50) && model.transport?.isPlaying == false
                && renderers.reported.activity == .paused
        }
        #expect(
            renderers.commands.suffix(5) == [
                .pause(on: tv.id), .seek(50, on: tv.id), .play(on: tv.id), .seek(50, on: tv.id),
                .pause(on: tv.id),
            ]
        )
        #expect(model.failureMessage == nil)
    }

    @Test("a paused renderer that still won't seek is paused again and says why")
    func pausedSeekRefused() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.refuse(.seek, with: RendererUnavailable())
        model.seek(to: 50)
        await wait { model.failureMessage != nil }
        #expect(model.failureMessage == "The TV didn’t answer.")
        #expect(
            renderers.commands.suffix(4) == [
                .seek(50, on: tv.id), .play(on: tv.id), .seek(50, on: tv.id), .pause(on: tv.id),
            ]
        )
        #expect(renderers.reported.activity == .paused)
    }

    @Test("a paused renderer that won't seek plays for the seek and pauses again")
    func pausedSeek() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()
        renderers.refuseSeekingWhilePaused()
        model.seek(to: 50)
        await wait { near(model.transport?.position, 50) && renderers.reported.activity == .paused }
        #expect(
            renderers.commands.suffix(4) == [
                .seek(50, on: tv.id), .play(on: tv.id), .seek(50, on: tv.id), .pause(on: tv.id),
            ]
        )
        #expect(model.transport?.isPlaying == false)
        #expect(model.failureMessage == nil)
    }

    @Test("a video opened while on a renderer plays on that renderer")
    func openOnRenderer() async throws {
        try await openPausedVideo(at: 0)
        try await playOnTV()

        model.open(Clips.second)
        #expect(model.transport == nil)
        #expect(model.destination == .renderer(tv))
        await wait { publisher.requests.count == 2 }
        publisher.respond(to: 1, with: Clips.published("second"))
        await wait { model.transport != nil }
        #expect(
            renderers.commands.contains(
                .load(Clips.published("second"), title: "Dig - S01E02", on: tv.id)
            )
        )
        #expect(model.transport?.isPlaying == true)
        #expect(model.player.rate == 0)
    }

    @Test("with no video ready, choosing a renderer does nothing")
    func nothingOpen() async {
        model.play(on: .renderer(tv))
        await settle()
        #expect(model.destination == .mac)
        #expect(renderers.commands.isEmpty)
    }
}

extension [FakeRenderers.Command] {
    /// The time of the first seek, if any.
    fileprivate var seekTime: TimeInterval? {
        for command in self {
            if case .seek(let time, _) = command { return time }
        }
        return nil
    }
}
