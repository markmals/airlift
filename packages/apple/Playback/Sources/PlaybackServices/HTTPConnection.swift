import Foundation
import Network
import PlaybackDomain
import UniformTypeIdentifiers
import os

/// Serves HTTP/1.1 requests on one client connection until either side closes it.
struct HTTPConnection {
    private static let maxHeadSize = 16 * 1024
    private static let chunkSize = 1 << 20
    private static let log = Logger(subsystem: "me.malstrom.airlift", category: "server")

    let connection: NWConnection
    let catalog: MediaCatalog

    func run() async {
        connection.start(queue: DispatchQueue(label: "me.malstrom.airlift.connection"))
        defer { connection.cancel() }
        var buffer = Data()
        do {
            while true {
                switch try await readHead(into: &buffer) {
                case .closed:
                    return
                case .rejected(let status):
                    try await send(.rejection(status), for: nil)
                    return
                case .request(let request):
                    guard try await respond(to: request) else { return }
                }
            }
        } catch {
            // The client went away mid-response, as a TV does when it drops a range it no
            // longer needs after a seek. Nothing is left to answer.
        }
    }

    private enum HeadOutcome {
        case request(HTTPRequestHead)
        case rejected(HTTPResponseHead.Status)
        case closed
    }

    /// Reads until a whole request head is buffered, leaving any bytes after it for the next
    /// request.
    private func readHead(into buffer: inout Data) async throws -> HeadOutcome {
        while true {
            if let end = buffer.range(of: HTTPRequestHead.terminator) {
                let head = HTTPRequestHead(buffer[..<end.lowerBound])
                buffer = Data(buffer[end.upperBound...])
                return head.map(HeadOutcome.request) ?? .rejected(.badRequest)
            }
            if buffer.count > Self.maxHeadSize {
                return .rejected(.requestHeaderFieldsTooLarge)
            }
            guard let bytes = try await connection.receiveBytes() else { return .closed }
            buffer.append(bytes)
        }
    }

    /// Answers one request and returns whether the connection stays open.
    private func respond(to request: HTTPRequestHead) async throws -> Bool {
        let fileURL = catalog.file(at: request.path)
        let response = MediaResponse(for: request, file: fileURL.flatMap(servedFile))
        try await send(response, for: request)
        if let body = response.body, let fileURL {
            try await sendFile(fileURL, bytes: body)
        }
        return response.keepsAlive
    }

    private func send(_ response: MediaResponse, for request: HTTPRequestHead?) async throws {
        let peer = "\(connection.endpoint)"
        let line = request.map { "\($0.method) \($0.path)" } ?? "(unreadable request)"
        let range = request?.field("Range") ?? "-"
        let status = response.head.status.rawValue
        // Debug level: a local player asks for many small ranges, too many to persist.
        Self.log.debug(
            "\(peer, privacy: .public) \(line, privacy: .private) range=\(range, privacy: .public) → \(status, privacy: .public)"
        )
        try await connection.sendBytes(response.head.serialized())
    }

    private func sendFile(_ fileURL: URL, bytes: ClosedRange<Int64>) async throws {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(bytes.lowerBound))
        var remaining = bytes.upperBound - bytes.lowerBound + 1
        while remaining > 0 {
            let count = Int(min(Int64(Self.chunkSize), remaining))
            guard let chunk = try handle.read(upToCount: count), !chunk.isEmpty else {
                // The file shrank after the head promised its length; closing the connection
                // is the only honest end to this response.
                throw CocoaError(.fileReadUnknown)
            }
            try await connection.sendBytes(chunk)
            remaining -= Int64(chunk.count)
        }
    }

    /// The size and MIME type of a published file; nil once it no longer exists.
    private func servedFile(at fileURL: URL) -> ServedFile? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        guard let size = attributes?[.size] as? Int64 else { return nil }
        let type = UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType
        return ServedFile(size: size, contentType: type ?? "application/octet-stream")
    }
}
