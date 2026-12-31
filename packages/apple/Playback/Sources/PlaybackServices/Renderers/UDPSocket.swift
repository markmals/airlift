import Darwin
import Foundation

/// An IPv4 UDP socket on a port the system chooses, closed when it goes out of scope. Every
/// call blocks, so it belongs on a thread of its own, never the cooperative pool.
struct UDPSocket: ~Copyable {
    private let descriptor: Int32

    init() throws(POSIXError) {
        descriptor = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard descriptor >= 0 else { throw .current }
    }

    deinit {
        close(descriptor)
    }

    /// Sends multicast datagrams out of the interface with `address` rather than the one the
    /// default route picks, which may be a VPN tunnel that doesn't reach the TV.
    func sendMulticast(from address: String) throws(POSIXError) {
        var interface = Self.ipv4(address)
        let status = setsockopt(
            descriptor,
            IPPROTO_IP,
            IP_MULTICAST_IF,
            &interface,
            socklen_t(MemoryLayout<in_addr>.size)
        )
        guard status == 0 else { throw .current }
    }

    func send(_ datagram: Data, to host: String, port: UInt16) throws(POSIXError) {
        var destination = sockaddr_in()
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = port.bigEndian
        destination.sin_addr = Self.ipv4(host)
        let sent = datagram.withUnsafeBytes { bytes in
            withUnsafePointer(to: &destination) { address in
                address.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(
                        descriptor,
                        bytes.baseAddress,
                        bytes.count,
                        0,
                        $0,
                        socklen_t(MemoryLayout<sockaddr_in>.size)
                    )
                }
            }
        }
        guard sent >= 0 else { throw .current }
    }

    /// The next datagram to arrive within `timeout`, or nil when none does.
    func receive(waitingUpTo timeout: Duration) throws(POSIXError) -> Data? {
        var entry = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        let milliseconds = Int32(max(0, (timeout / .milliseconds(1)).rounded(.up)))
        let ready = poll(&entry, 1, milliseconds)
        if ready < 0, errno != EINTR { throw .current }
        guard ready > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: 8192)
        let count = recv(descriptor, &buffer, buffer.count, 0)
        guard count >= 0 else { throw .current }
        return Data(buffer[..<count])
    }

    /// `address` as an IPv4 address; callers pass numeric addresses only.
    private static func ipv4(_ address: String) -> in_addr {
        var parsed = in_addr()
        let status = inet_pton(AF_INET, address, &parsed)
        precondition(status == 1, "\(address) is not a numeric IPv4 address")
        return parsed
    }
}

extension POSIXError {
    /// The error the last failed system call left in `errno`.
    fileprivate static var current: POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
