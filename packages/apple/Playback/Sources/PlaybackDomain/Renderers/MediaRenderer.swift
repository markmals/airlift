import Foundation

/// A TV or other DLNA media renderer on the local network: a device that plays a URL it is
/// handed, fetching the media itself.
public struct MediaRenderer: Identifiable, Hashable, Sendable {
    /// The device's unique device name (its UPnP UDN), the same in every search.
    public let id: String
    /// The name the device gives itself, as Airlift's menus show it.
    public let name: String
    /// Where the device's AVTransport service takes control requests.
    public let controlURL: URL

    public init(id: String, name: String, controlURL: URL) {
        self.id = id
        self.name = name
        self.controlURL = controlURL
    }
}
