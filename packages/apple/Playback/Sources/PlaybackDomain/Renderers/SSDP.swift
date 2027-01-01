import Foundation

/// SSDP, the multicast protocol UPnP devices answer searches on.
public enum SSDP {
    /// The multicast group every UPnP device listens to.
    public static let groupAddress = "239.255.255.250"
    /// The port devices listen on for searches, in the group.
    public static let port: UInt16 = 1900

    /// A search for devices that play URLs they are handed. `MX: 2` lets each device wait up to
    /// two seconds before answering, so that many devices don't answer at once; a search
    /// listens a little longer than that.
    public static let mediaRendererSearch = Data(
        """
        M-SEARCH * HTTP/1.1\r\n\
        HOST: \(groupAddress):\(port)\r\n\
        MAN: "ssdp:discover"\r\n\
        MX: 2\r\n\
        ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\
        \r\n
        """.utf8
    )
}
