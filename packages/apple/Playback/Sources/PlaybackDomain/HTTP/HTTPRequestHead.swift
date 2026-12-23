import Foundation

/// The request line and header fields of one HTTP/1.1 request.
public struct HTTPRequestHead: Equatable, Sendable {
    /// The blank line that ends a request head.
    public static let terminator = Data("\r\n\r\n".utf8)

    public var method: String
    /// The path as the client sent it (still percent-encoded), without any query.
    public var path: String
    public var version: String
    private var fields: [String: String]

    /// Parses the bytes of a head, up to but not including its terminating blank line.
    public init?(_ bytes: Data) {
        let lines = String(decoding: bytes, as: UTF8.self).components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ", omittingEmptySubsequences: false)
        guard requestLine.count == 3, requestLine[1].hasPrefix("/") else { return nil }
        method = String(requestLine[0])
        path = String(requestLine[1].prefix { $0 != "?" })
        version = String(requestLine[2])

        fields = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let name = line[..<colon].lowercased()
            fields[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
    }

    /// The value of a header field; names match case-insensitively.
    public func field(_ name: String) -> String? {
        fields[name.lowercased()]
    }

    /// Whether the client expects the connection to stay open after the response.
    public var keepsAlive: Bool {
        let connection = field("Connection")?.lowercased()
        if version == "HTTP/1.0" {
            return connection == "keep-alive"
        }
        return connection != "close"
    }
}
