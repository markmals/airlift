import Foundation
import Testing

@testable import PlaybackServices

/// Exercises the server over loopback the way a player does: whole-file reads, seeks with
/// byte ranges, and HEAD probes.
@Suite("Media server")
final class MediaServerTests {
    /// Larger than one 1 MiB send chunk, so whole-file reads stream in several pieces.
    private let contents = Data((0..<(3 << 20)).map { UInt8(truncatingIfNeeded: $0 &* 31) })
    private let session = URLSession(configuration: .ephemeral)
    private let catalog = MediaCatalog()
    private let fileURL = FileManager.default.temporaryDirectory
        .appending(component: "airlift-\(UUID().uuidString) clip.mp4")
    private let server: MediaServer
    private let url: URL

    init() async throws {
        try contents.write(to: fileURL)
        server = try await MediaServer.start(serving: catalog)
        let origin = try #require(URL(string: "http://127.0.0.1:\(server.port)"))
        url = catalog.publish(fileURL, origin: origin)
    }

    deinit {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func fetch(_ url: URL, method: String = "GET", range: String? = nil) async throws
        -> (Data, HTTPURLResponse)
    {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(range, forHTTPHeaderField: "Range")
        let (data, response) = try await session.data(for: request)
        return (data, try #require(response as? HTTPURLResponse))
    }

    @Test("Serves the whole file")
    func wholeFile() async throws {
        let (data, response) = try await fetch(url)
        #expect(response.statusCode == 200)
        #expect(response.value(forHTTPHeaderField: "Content-Type") == "video/mp4")
        #expect(response.value(forHTTPHeaderField: "Accept-Ranges") == "bytes")
        #expect(data == contents)
    }

    @Test("Serves an open-ended seek and a bounded range from the same file")
    func ranges() async throws {
        let (tail, tailResponse) = try await fetch(url, range: "bytes=3000000-")
        #expect(tailResponse.statusCode == 206)
        #expect(
            tailResponse.value(forHTTPHeaderField: "Content-Range")
                == "bytes 3000000-3145727/3145728"
        )
        #expect(tail == contents[3_000_000...])

        let (slice, sliceResponse) = try await fetch(url, range: "bytes=10-19")
        #expect(sliceResponse.statusCode == 206)
        #expect(slice == contents[10...19])
    }

    @Test("HEAD reports the length a GET would send, without a body")
    func head() async throws {
        let (data, response) = try await fetch(url, method: "HEAD")
        #expect(response.statusCode == 200)
        #expect(response.value(forHTTPHeaderField: "Content-Length") == String(contents.count))
        #expect(data.isEmpty)
    }

    @Test("A range past the end is answered with 416")
    func unsatisfiable() async throws {
        let (_, response) = try await fetch(url, range: "bytes=99999999-")
        #expect(response.statusCode == 416)
        #expect(response.value(forHTTPHeaderField: "Content-Range") == "bytes */3145728")
    }

    @Test("Withdrawn and unknown paths are not found")
    func notFound() async throws {
        catalog.withdraw(url)
        #expect(try await fetch(url).1.statusCode == 404)

        let guessed = url.deletingLastPathComponent().deletingLastPathComponent()
            .appending(components: "not-a-token", "clip.mp4")
        #expect(try await fetch(guessed).1.statusCode == 404)
    }
}
