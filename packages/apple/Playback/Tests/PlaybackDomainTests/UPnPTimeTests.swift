import Foundation
import Testing

@testable import PlaybackDomain

@Suite("UPnP times")
struct UPnPTimeTests {
    @Test(
        "Formats seconds as H:MM:SS, to the nearest second and never before the start",
        arguments: [
            (0, "0:00:00"), (1200, "0:20:00"), (1200.4, "0:20:00"), (1200.6, "0:20:01"),
            (3725, "1:02:05"), (36000, "10:00:00"), (-5, "0:00:00"),
        ] as [(TimeInterval, String)]
    )
    func formats(seconds: TimeInterval, text: String) {
        #expect(UPnPTime.string(from: seconds) == text)
    }

    @Test(
        "Parses hours of any width, two-digit minutes and seconds, and a decimal fraction",
        arguments: [
            ("00:37:07", 2227), ("0:20:00", 1200), ("1:02:05.500", 3725.5), ("123:00:00", 442_800),
        ] as [(String, TimeInterval)]
    )
    func parses(text: String, seconds: TimeInterval) {
        #expect(UPnPTime.seconds(from: text) == seconds)
    }

    @Test(
        "Reads values renderers send in place of a time, and malformed times, as no time",
        arguments: [
            "NOT_IMPLEMENTED", "", "0:60:00", "0:00:60", "1:2:3", "-1:00:00", "+1:00:00",
            "0:00:00.", "0:00", "--:--:--",
        ]
    )
    func rejects(text: String) {
        #expect(UPnPTime.seconds(from: text) == nil)
    }

    @Test(
        "A formatted time parses back to the same whole seconds",
        arguments: [0, 59, 3599, 86_461]
    )
    func roundTrips(seconds: Int) {
        let time = TimeInterval(seconds)
        #expect(UPnPTime.seconds(from: UPnPTime.string(from: time)) == time)
    }
}
