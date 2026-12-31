import AppKit
import PlaybackFeature
import PlaybackTestSupport
import Testing

@testable import Airlift

/// The AppKit shell's window: its title follows the model it owns.
@MainActor
@Suite("Player window", .timeLimit(.minutes(1)))
struct PlayerWindowTests {
    let publisher = ControlledPublisher()
    let player: PlayerWindow

    init() {
        player = PlayerWindow(publisher: publisher, renderers: FakeRenderers())
    }

    @Test("the window's title follows the open video")
    func title() async {
        defer { player.window.close() }
        #expect(player.window.title == "Airlift")
        player.model.open(Clips.second)
        await wait { player.window.title == "Dig - S01E02" }
        #expect(player.window.title == "Dig - S01E02")
    }
}
