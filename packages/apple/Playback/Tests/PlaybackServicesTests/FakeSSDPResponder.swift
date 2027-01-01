import Darwin
import Foundation
import Synchronization
import Testing

/// Answers SSDP searches on a loopback UDP socket the way devices answer the multicast group:
/// every search gets one answer per location, whatever it asked for.
final class FakeSSDPResponder: Sendable {
    let port: UInt16
    private let source: any DispatchSourceRead
    private let searches = Mutex<[String]>([])

    init(answeringWith locations: [URL]) throws {
        let descriptor = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        try #require(descriptor >= 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && getsockname(descriptor, $0, &length) == 0
            }
        }
        try #require(bound)
        port = UInt16(bigEndian: address.sin_port)

        source = DispatchSource.makeReadSource(
            fileDescriptor: descriptor,
            queue: DispatchQueue(label: "fake-ssdp")
        )
        source.setEventHandler { [weak self] in
            self?.answer(on: descriptor, with: locations)
        }
        source.setCancelHandler { close(descriptor) }
        source.activate()
    }

    deinit {
        source.cancel()
    }

    /// The searches received so far, as text.
    var receivedSearches: [String] {
        searches.withLock { $0 }
    }

    private func answer(on descriptor: Int32, with locations: [URL]) {
        var buffer = [UInt8](repeating: 0, count: 2048)
        let capacity = buffer.count
        var sender = sockaddr_storage()
        var senderLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let count = withUnsafeMutablePointer(to: &sender) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                recvfrom(descriptor, &buffer, capacity, 0, $0, &senderLength)
            }
        }
        guard count > 0 else { return }
        searches.withLock { $0.append(String(decoding: buffer[..<count], as: UTF8.self)) }

        for location in locations {
            let answer = Data(
                """
                HTTP/1.1 200 OK\r
                CACHE-CONTROL: max-age=1800\r
                LOCATION: \(location.absoluteString)\r
                ST: urn:schemas-upnp-org:device:MediaRenderer:1\r
                USN: uuid:fake::urn:schemas-upnp-org:device:MediaRenderer:1\r
                \r\n
                """.utf8
            )
            answer.withUnsafeBytes { bytes in
                withUnsafePointer(to: &sender) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        _ = sendto(descriptor, bytes.baseAddress, bytes.count, 0, $0, senderLength)
                    }
                }
            }
        }
    }
}
