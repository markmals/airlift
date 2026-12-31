import Foundation
import PlaybackFeature
import PlaybackTestSupport
import RemoteDomain
import Testing

@testable import Airlift

/// The shell's wiring between the player window's model and the remote's control server.
@MainActor
@Suite("Remote wiring", .timeLimit(.minutes(1)))
struct RemoteWiringTests {
    let publisher = ControlledPublisher()
    let model: PlaybackModel

    init() {
        model = PlaybackModel(publisher: publisher, renderers: FakeRenderers())
    }

    /// Opens the fixture video and waits until it plays with a known length.
    func openPlayableVideo() async throws {
        model.open(Clips.first)
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: try await VideoFixture.file())
        await wait { model.transport?.duration != nil && model.transport?.isPlaying == true }
    }

    var playback: RemotePlayback { RemoteWiring.playback(of: model) }

    @Test("the remote hears what the Mac plays: nothing, getting ready, ready, or failed")
    func playback() async throws {
        #expect(playback == .nothingOpen)

        model.open(Clips.first)
        #expect(playback == .preparing(title: "Dig - S01E01"))

        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: try await VideoFixture.file())
        await wait { model.transport?.duration != nil && model.transport?.isPlaying == true }
        // The position is the player's live time, so read the playback once.
        let ready = playback
        let transport = try #require(ready.transport)
        #expect(ready == .ready(title: "Dig - S01E01", transport: transport))
        #expect(transport.isPlaying)
        #expect(transport.duration == VideoFixture.duration)

        model.open(Clips.second)
        await wait { publisher.requests.count == 2 }
        publisher.fail(1, with: NetworkUnavailable())
        await wait { model.failureMessage != nil }
        #expect(playback == .failed(title: "Dig - S01E02", message: "The network is unavailable."))
    }

    @Test("the time the remote hears is the player's time when it is read")
    func liveTime() async throws {
        try await openPlayableVideo()
        RemoteWiring.perform(.pause, on: model)
        RemoteWiring.perform(.seek(to: 12), on: model)
        await wait { abs(model.currentTime - 12) < 0.5 && model.transport?.isPlaying == false }
        let transport = try #require(playback.transport)
        #expect(abs(transport.position - 12) < 0.5)
        #expect(transport.rate == 0)
    }

    @Test("remotes' commands drive the player")
    func commands() async throws {
        try await openPlayableVideo()
        RemoteWiring.perform(.pause, on: model)
        await wait { model.transport?.isPlaying == false }
        #expect(model.transport?.isPlaying == false)

        RemoteWiring.perform(.seek(to: 20), on: model)
        RemoteWiring.perform(.skip(by: -10), on: model)
        await wait { abs(model.currentTime - 10) < 0.5 }
        #expect(abs(model.currentTime - 10) < 0.5)

        RemoteWiring.perform(.play, on: model)
        await wait { model.transport?.isPlaying == true }
        #expect(model.transport?.isPlaying == true)
    }

    @Test("every change in what the Mac plays reaches the remote")
    func observesChanges() async throws {
        var changes = 0
        let observation = RemoteWiring.observe(model) { changes += 1 }
        defer { observation.cancel() }
        await wait { changes >= 1 }
        let initial = changes

        model.open(Clips.first)
        await wait { changes > initial }
        #expect(changes > initial)

        let beforePlaying = changes
        await wait { publisher.requests.count == 1 }
        publisher.respond(to: 0, with: try await VideoFixture.file())
        await wait { model.transport?.isPlaying == true && changes > beforePlaying }
        #expect(changes > beforePlaying)

        let beforePause = changes
        model.pause()
        await wait { changes > beforePause }
        #expect(changes > beforePause)
    }

    @Test("this Mac keeps one install ID and is named after the computer")
    func identity() throws {
        let suite = "RemoteWiringTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = RemoteWiring.identity(defaults: defaults)
        let second = RemoteWiring.identity(defaults: defaults)
        #expect(first.installID == second.installID)
        #expect(!first.name.isEmpty)
    }
}
