import Foundation

/// The status line and header fields of an HTTP/1.1 response.
public struct HTTPResponseHead: Equatable, Sendable {
    public enum Status: Int, Sendable {
        case ok = 200
        case partialContent = 206
        case badRequest = 400
        case notFound = 404
        case methodNotAllowed = 405
        case rangeNotSatisfiable = 416
        case requestHeaderFieldsTooLarge = 431

        var reason: String {
            switch self {
            case .ok: "OK"
            case .partialContent: "Partial Content"
            case .badRequest: "Bad Request"
            case .notFound: "Not Found"
            case .methodNotAllowed: "Method Not Allowed"
            case .rangeNotSatisfiable: "Range Not Satisfiable"
            case .requestHeaderFieldsTooLarge: "Request Header Fields Too Large"
            }
        }
    }

    public struct Field: Equatable, Sendable {
        public var name: String
        public var value: String
    }

    public var status: Status
    public var fields: [Field]

    public func serialized() -> Data {
        var text = "HTTP/1.1 \(status.rawValue) \(status.reason)\r\n"
        for field in fields {
            text += "\(field.name): \(field.value)\r\n"
        }
        text += "\r\n"
        return Data(text.utf8)
    }
}
