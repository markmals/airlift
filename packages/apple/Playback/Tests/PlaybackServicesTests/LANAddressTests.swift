import Testing

@testable import PlaybackServices

@Suite("LAN address")
struct LANAddressTests {
    @Test("Picks the Wi-Fi or Ethernet address over VPN tunnels and self-assigned addresses")
    func picksReachableAddress() {
        let interfaces = [
            LANAddress.Interface(name: "utun4", address: "10.8.0.2"),
            LANAddress.Interface(name: "en5", address: "169.254.12.7"),
            LANAddress.Interface(name: "en0", address: "192.168.1.216"),
        ]
        #expect(LANAddress.best(among: interfaces) == "192.168.1.216")
    }

    @Test("Finds no address when the Mac is only on a VPN")
    func vpnOnly() {
        #expect(LANAddress.best(among: [.init(name: "utun4", address: "10.8.0.2")]) == nil)
    }
}
