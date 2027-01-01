import Foundation

/// A device's answer to an SSDP search: an HTTP-style head, alone in one UDP datagram.
public struct SSDPResponse: Equatable, Sendable {
    /// Where the device's description is, which names it and lists its services.
    public var location: URL
    /// The search target the device answered for (`ST`).
    public var searchTarget: String?
    /// The device's unique service name (`USN`): its UDN and the target it answered for.
    public var uniqueServiceName: String?

    /// Parses one datagram; nil when it isn't a successful answer with a description URL.
    ///
    /// Devices are lenient about SSDP's line endings and header case, so this accepts bare
    /// newlines, matches names case-insensitively and skips lines it can't read.
    public init?(_ datagram: Data) {
        let lines = String(decoding: datagram, as: UTF8.self).split(whereSeparator: \.isNewline)
        guard let statusLine = lines.first, statusLine.hasPrefix("HTTP/"),
            statusLine.split(separator: " ").dropFirst().first == "200"
        else { return nil }

        var fields: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            fields[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        guard let location = fields["location"].flatMap(URL.init(string:)),
            location.scheme == "http" || location.scheme == "https", location.host() != nil
        else { return nil }
        self.location = location
        searchTarget = fields["st"]
        uniqueServiceName = fields["usn"]
    }
}
