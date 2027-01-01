import Foundation

extension MediaRenderer {
    // Any version of either type matches: later versions still answer version 1's actions.
    private static let rendererType = "urn:schemas-upnp-org:device:MediaRenderer:"
    private static let avTransportType = "urn:schemas-upnp-org:service:AVTransport:"

    /// Reads a UPnP device description, the XML at the location a device gave in its SSDP
    /// answer; nil when it describes no media renderer with an AVTransport service.
    ///
    /// The renderer can be the root device or nested in its `deviceList`, as when a TV describes
    /// itself as several devices. Its control URL is usually relative, resolved against the
    /// description's `URLBase` or, without one, `location`.
    public init?(deviceDescription: Data, location: URL) {
        guard let root = XMLTree(parsing: deviceDescription),
            let rootDevice = root.child("device"),
            let found = Self.renderer(in: rootDevice),
            let udn = found.device.text(of: "UDN"),
            let name = found.device.text(of: "friendlyName")
        else { return nil }
        let base = root.text(of: "URLBase").flatMap(URL.init(string:)) ?? location
        guard let controlURL = URL(string: found.controlPath, relativeTo: base)?.absoluteURL
        else { return nil }
        self.init(id: udn, name: name, controlURL: controlURL)
    }

    /// The first media renderer among `device` and the devices inside it, with its AVTransport
    /// service's control URL as written.
    private static func renderer(in device: XMLTree) -> (device: XMLTree, controlPath: String)? {
        if device.text(of: "deviceType")?.hasPrefix(rendererType) == true,
            let controlPath = avTransportControlPath(of: device)
        {
            return (device, controlPath)
        }
        for nested in device.child("deviceList")?.children ?? [] {
            if let found = renderer(in: nested) { return found }
        }
        return nil
    }

    private static func avTransportControlPath(of device: XMLTree) -> String? {
        let services = device.child("serviceList")?.children ?? []
        let avTransport = services.first {
            $0.text(of: "serviceType")?.hasPrefix(avTransportType) == true
        }
        return avTransport?.text(of: "controlURL")
    }
}
