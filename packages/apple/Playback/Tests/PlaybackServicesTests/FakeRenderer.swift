import Foundation
import Network
import PlaybackDomain
import Synchronization

@testable import PlaybackServices

/// A renderer's HTTP side on loopback: serves device descriptions at the paths it is given and
/// answers AVTransport control requests, recording each.
final class FakeRenderer: Sendable {
    /// One control request as the renderer received it.
    struct ControlRequest: Sendable {
        var path: String
        /// The action named in `SOAPACTION`.
        var action: String
        var soapAction: String?
        var contentType: String?
        var body: Data

        /// The text of the first element in the body called `name`, whatever its prefix.
        func text(of name: String) throws -> String? {
            try XMLDocument(data: body).nodes(forXPath: "//*[local-name()='\(name)']").first?
                .stringValue
        }
    }

    let origin: URL
    private let listener: NWListener
    private let exchange = Exchange()

    init() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let exchange = exchange
        listener.newConnectionHandler = { connection in
            Task { await exchange.serve(connection) }
        }
        let port = try await Self.start(listener)
        origin = URL(string: "http://127.0.0.1:\(port)")!
    }

    deinit {
        listener.cancel()
    }

    func url(_ path: String) -> URL {
        origin.appending(path: path)
    }

    /// Serves `description` to GET requests for `path`.
    func describe(_ path: String, as description: String) {
        exchange.state.withLock { $0.descriptions[path] = description }
    }

    /// Answers `action` with `status` and `body` instead of an empty success.
    func answer(_ action: String, status: Int = 200, body: String) {
        exchange.state.withLock { $0.answers[action] = (status, body) }
    }

    var controlRequests: [ControlRequest] {
        exchange.state.withLock { $0.controlRequests }
    }

    /// The paths of every description fetched, in order.
    var fetchedDescriptions: [String] {
        exchange.state.withLock { $0.fetchedDescriptions }
    }

    /// A SOAP envelope around `body`, as renderers answer.
    static func envelope(_ body: String) -> String {
        """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" \
        s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>\(body)</s:Body>\
        </s:Envelope>
        """
    }

    private static func start(_ listener: NWListener) async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port!.rawValue)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: DispatchQueue(label: "fake-renderer"))
        }
    }
}

/// What the fake serves and what it has received, shared with its connections.
private final class Exchange: Sendable {
    struct State {
        var descriptions: [String: String] = [:]
        var answers: [String: (status: Int, body: String)] = [:]
        var controlRequests: [FakeRenderer.ControlRequest] = []
        var fetchedDescriptions: [String] = []
    }

    let state = Mutex(State())

    /// Answers one request, then closes the connection.
    func serve(_ connection: NWConnection) async {
        connection.start(queue: DispatchQueue(label: "fake-renderer.connection"))
        defer { connection.cancel() }
        guard case (let head, let body)? = try? await Self.readRequest(from: connection) else {
            return
        }
        let (status, reply) = respond(to: head, body: body)
        let bytes = Data(reply.utf8)
        let reason = HTTPURLResponse.localizedString(forStatusCode: status)
        let headText =
            "HTTP/1.1 \(status) \(reason)\r\nContent-Type: text/xml; charset=\"utf-8\"\r\n"
            + "Content-Length: \(bytes.count)\r\nConnection: close\r\n\r\n"
        try? await connection.sendBytes(Data(headText.utf8) + bytes)
    }

    private func respond(to head: HTTPRequestHead, body: Data) -> (Int, String) {
        state.withLock { state in
            if head.method == "GET" {
                state.fetchedDescriptions.append(head.path)
                return state.descriptions[head.path].map { (200, $0) } ?? (404, "")
            }
            let soapAction = head.field("SOAPACTION")
            let action = soapAction?.split(separator: "#").last?
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let request = FakeRenderer.ControlRequest(
                path: head.path,
                action: action ?? "",
                soapAction: soapAction,
                contentType: head.field("Content-Type"),
                body: body
            )
            state.controlRequests.append(request)
            let emptySuccess = FakeRenderer.envelope(
                "<u:\(request.action)Response "
                    + "xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\"/>"
            )
            return state.answers[request.action] ?? (200, emptySuccess)
        }
    }

    /// The head and body of the request on `connection`, or nil when the client closes first.
    private static func readRequest(from connection: NWConnection) async throws
        -> (HTTPRequestHead, Data)?
    {
        var buffer = Data()
        var headEnd = buffer.range(of: HTTPRequestHead.terminator)
        while headEnd == nil {
            guard let bytes = try await connection.receiveBytes() else { return nil }
            buffer.append(bytes)
            headEnd = buffer.range(of: HTTPRequestHead.terminator)
        }
        guard let headEnd, let head = HTTPRequestHead(buffer[..<headEnd.lowerBound]) else {
            return nil
        }
        var body = Data(buffer[headEnd.upperBound...])
        let length = head.field("Content-Length").flatMap { Int($0) } ?? 0
        while body.count < length {
            guard let bytes = try await connection.receiveBytes() else { return nil }
            body.append(bytes)
        }
        return (head, body)
    }
}
