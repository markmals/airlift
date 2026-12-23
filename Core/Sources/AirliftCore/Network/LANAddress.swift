import Darwin

/// The IPv4 address that devices on the local network, such as a TV, use to reach this Mac.
public enum LANAddress {
    public struct Interface: Equatable, Sendable {
        public var name: String
        public var address: String

        public init(name: String, address: String) {
            self.name = name
            self.address = address
        }
    }

    /// The address to put in URLs handed to AirPlay receivers, or nil when the Mac is on no
    /// Wi-Fi or Ethernet network.
    public static func current() -> String? {
        best(among: activeIPv4Interfaces())
    }

    /// Picks a Wi-Fi or Ethernet port (`en*`); VPN tunnels and bridges aren't on the TV's
    /// network. Self-assigned 169.254 addresses are skipped because a TV on the router's
    /// network can't reach them.
    static func best(among interfaces: [Interface]) -> String? {
        interfaces.first { $0.name.hasPrefix("en") && !$0.address.hasPrefix("169.254.") }?.address
    }

    private static func activeIPv4Interfaces() -> [Interface] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }

        var interfaces: [Interface] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(entry.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0,
                let address = entry.pointee.ifa_addr,
                address.pointee.sa_family == UInt8(AF_INET)
            else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(
                address,
                socklen_t(address.pointee.sa_len),
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard status == 0 else { continue }
            interfaces.append(
                Interface(
                    name: String(cString: entry.pointee.ifa_name),
                    address: String(
                        decoding: host.prefix { $0 != 0 }.map(UInt8.init),
                        as: UTF8.self
                    )
                )
            )
        }
        return interfaces
    }
}
