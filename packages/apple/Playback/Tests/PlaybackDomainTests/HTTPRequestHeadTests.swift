import Foundation
import Testing

@testable import PlaybackDomain

@Suite("Request heads")
struct HTTPRequestHeadTests {
    private func head(_ text: String) -> HTTPRequestHead? {
        HTTPRequestHead(Data(text.utf8))
    }

    @Test("Parses the request line, drops the query, and matches fields case-insensitively")
    func parsesRequest() throws {
        let request = try #require(
            head(
                "GET /media/abc/Dig%20-%20S01E02.mp4?t=1 HTTP/1.1\r\nHost: 192.168.1.216\r\nrange: bytes=0-"
            )
        )
        #expect(request.method == "GET")
        #expect(request.path == "/media/abc/Dig%20-%20S01E02.mp4")
        #expect(request.field("Range") == "bytes=0-")
        #expect(request.keepsAlive)
    }

    @Test("HTTP/1.1 keeps the connection unless asked to close; HTTP/1.0 only when asked")
    func keepAlive() throws {
        #expect(try #require(head("GET / HTTP/1.1\r\nConnection: close")).keepsAlive == false)
        #expect(try #require(head("GET / HTTP/1.0")).keepsAlive == false)
        #expect(try #require(head("GET / HTTP/1.0\r\nConnection: Keep-Alive")).keepsAlive)
    }

    @Test(
        "Rejects heads that aren't HTTP requests",
        arguments: ["GARBAGE", "GET / HTTP/1.1\r\nno colon"]
    )
    func rejectsMalformed(text: String) {
        #expect(head(text) == nil)
    }
}
