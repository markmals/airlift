import Foundation
import PlaybackDomain
import Testing

@Suite("Transport")
struct TransportTests {
    let known = Transport(isPlaying: true, position: 12, rate: 1, duration: 30)
    let unknown = Transport(isPlaying: true, position: 12, rate: 1, duration: nil)

    @Test("a time inside the video stays as it is")
    func inside() {
        #expect(known.clamped(17.5) == 17.5)
        #expect(known.clamped(0) == 0)
        #expect(known.clamped(30) == 30)
    }

    @Test("a time before the start clamps to the start")
    func beforeStart() {
        #expect(known.clamped(-4) == 0)
        #expect(unknown.clamped(-4) == 0)
    }

    @Test("a time past a known duration clamps to the duration")
    func pastEnd() {
        #expect(known.clamped(45) == 30)
    }

    @Test("with the duration unknown, nothing caps a later time")
    func unknownDuration() {
        #expect(unknown.clamped(5_000) == 5_000)
    }
}
