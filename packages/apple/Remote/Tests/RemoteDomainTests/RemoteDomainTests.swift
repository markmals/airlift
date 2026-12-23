import Foundation
import RemoteDomain
import Testing

@Suite("Remote key")
struct RemoteKeyTests {
    @Test("a key is exactly 32 bytes")
    func length() {
        #expect(RemoteKey(bytes: Data(count: 32)) != nil)
        #expect(RemoteKey(bytes: Data(count: 31)) == nil)
        #expect(RemoteKey(bytes: Data(count: 33)) == nil)
        #expect(RemoteKey(bytes: Data()) == nil)
    }

    @Test("new keys are full length and differ from each other")
    func random() {
        let keys = (0..<8).map { _ in RemoteKey.random() }
        #expect(keys.allSatisfy { $0.bytes.count == RemoteKey.byteCount })
        #expect(Set(keys.map(\.bytes)).count == keys.count)
    }

    @Test("describing a key never shows its bytes")
    func redacted() throws {
        let key = try #require(RemoteKey(bytes: Data(repeating: 0xAB, count: 32)))
        for text in [String(describing: key), String(reflecting: key), "\(key)"] {
            #expect(!text.localizedCaseInsensitiveContains("ab"))
            #expect(!text.contains("171"))
        }
    }
}

@Suite("Remote transport")
struct RemoteTransportTests {
    @Test("while playing, time advances at the rate from the reported position")
    func advances() {
        let transport = RemoteTransport(isPlaying: true, position: 100, rate: 1, duration: 600)
        #expect(transport.position(after: .zero) == 100)
        #expect(transport.position(after: .seconds(2.5)) == 102.5)
        let fast = RemoteTransport(isPlaying: true, position: 100, rate: 2, duration: 600)
        #expect(fast.position(after: .seconds(3)) == 106)
    }

    @Test("while paused or waiting for data, time stays where it was")
    func holds() {
        let paused = RemoteTransport(isPlaying: false, position: 100, rate: 0, duration: 600)
        #expect(paused.position(after: .seconds(30)) == 100)
        let waiting = RemoteTransport(isPlaying: true, position: 100, rate: 0, duration: 600)
        #expect(waiting.position(after: .seconds(30)) == 100)
    }

    @Test("time never passes the end of the video, and runs on when the length is unknown")
    func clamps() {
        let nearEnd = RemoteTransport(isPlaying: true, position: 598, rate: 1, duration: 600)
        #expect(nearEnd.position(after: .seconds(10)) == 600)
        let unknown = RemoteTransport(isPlaying: true, position: 598, rate: 1, duration: nil)
        #expect(unknown.position(after: .seconds(10)) == 608)
    }
}

@Suite("Remote protocol")
struct RemoteProtocolTests {
    @Test("the same version talks; otherwise the older side needs the update")
    func compatibility() {
        #expect(RemoteProtocol.compatibility(ofPeer: 3, local: 3) == .compatible)
        #expect(RemoteProtocol.compatibility(ofPeer: 4, local: 3) == .updateThisApp)
        #expect(RemoteProtocol.compatibility(ofPeer: 2, local: 3) == .updatePeerApp)
    }

    @Test(
        "every message survives a frame",
        arguments: [
            RemoteMessage.hello(RemoteHello()),
            .hello(
                RemoteHello(
                    protocolVersion: 2,
                    mac: MacIdentity(installID: UUID(), name: "Studio")
                )
            ),
            .playback(.nothingOpen),
            .playback(.preparing(title: "Dig - S01E02")),
            .playback(
                .ready(
                    title: "Dig - S01E02",
                    transport: RemoteTransport(
                        isPlaying: true,
                        position: 12.5,
                        rate: 1,
                        duration: nil
                    )
                )
            ),
            .playback(.failed(title: nil, message: "The network is unavailable.")),
            .command(.play),
            .command(.pause),
            .command(.seek(to: 600)),
            .command(.skip(by: -10)),
        ]
    )
    func roundTrip(message: RemoteMessage) throws {
        #expect(try RemoteMessage(decoding: message.encoded()) == message)
    }

    @Test("a frame that isn't a message is refused")
    func garbage() {
        #expect(throws: (any Error).self) { try RemoteMessage(decoding: Data("hello".utf8)) }
        #expect(throws: (any Error).self) {
            try RemoteMessage(decoding: Data(#"{"command":{"open":{}}}"#.utf8))
        }
    }
}
