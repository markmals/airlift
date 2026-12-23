/// A published file as the response logic sees it.
public struct ServedFile: Sendable {
    public var size: Int64
    public var contentType: String

    public init(size: Int64, contentType: String) {
        self.size = size
        self.contentType = contentType
    }
}

/// What to send for one request, decided before touching the network.
public struct MediaResponse: Sendable {
    public var head: HTTPResponseHead
    /// The file bytes that follow the head; nil for HEAD requests and errors.
    public var body: ClosedRange<Int64>?
    /// Whether the connection stays open for another request afterwards.
    public var keepsAlive: Bool

    /// - Parameter file: The file the request path names, or nil when it names none.
    public init(for request: HTTPRequestHead, file: ServedFile?) {
        guard request.method == "GET" || request.method == "HEAD" else {
            // Any request body is left unread, so the connection can't carry another request.
            self = .empty(
                .methodNotAllowed,
                extraFields: [.init(name: "Allow", value: "GET, HEAD")]
            )
            return
        }
        guard let file else {
            self = .empty(.notFound, keepsAlive: request.keepsAlive)
            return
        }

        var fields: [HTTPResponseHead.Field] = [
            .init(name: "Content-Type", value: file.contentType),
            .init(name: "Accept-Ranges", value: "bytes"),
        ]
        let status: HTTPResponseHead.Status
        let bytes: ClosedRange<Int64>?
        switch ByteRange(header: request.field("Range"), fileSize: file.size) {
        case .whole:
            status = .ok
            bytes = file.size > 0 ? 0...(file.size - 1) : nil
        case .partial(let range):
            status = .partialContent
            bytes = range
            fields.append(
                .init(
                    name: "Content-Range",
                    value: "bytes \(range.lowerBound)-\(range.upperBound)/\(file.size)"
                )
            )
        case .unsatisfiable:
            status = .rangeNotSatisfiable
            bytes = nil
            fields.append(.init(name: "Content-Range", value: "bytes */\(file.size)"))
        }
        let length = bytes.map { $0.upperBound - $0.lowerBound + 1 } ?? 0
        fields.append(.init(name: "Content-Length", value: String(length)))
        fields.append(Self.connectionField(keepsAlive: request.keepsAlive))

        self = MediaResponse(
            head: HTTPResponseHead(status: status, fields: fields),
            body: request.method == "HEAD" ? nil : bytes,
            keepsAlive: request.keepsAlive
        )
    }

    /// The answer to bytes that don't form a request this server reads; the connection
    /// closes after it.
    public static func rejection(_ status: HTTPResponseHead.Status) -> MediaResponse {
        .empty(status)
    }

    private init(head: HTTPResponseHead, body: ClosedRange<Int64>?, keepsAlive: Bool) {
        self.head = head
        self.body = body
        self.keepsAlive = keepsAlive
    }

    private static func empty(
        _ status: HTTPResponseHead.Status,
        keepsAlive: Bool = false,
        extraFields: [HTTPResponseHead.Field] = []
    ) -> MediaResponse {
        let fields =
            extraFields + [
                .init(name: "Content-Length", value: "0"),
                connectionField(keepsAlive: keepsAlive),
            ]
        return MediaResponse(
            head: HTTPResponseHead(status: status, fields: fields),
            body: nil,
            keepsAlive: keepsAlive
        )
    }

    private static func connectionField(keepsAlive: Bool) -> HTTPResponseHead.Field {
        .init(name: "Connection", value: keepsAlive ? "keep-alive" : "close")
    }
}
