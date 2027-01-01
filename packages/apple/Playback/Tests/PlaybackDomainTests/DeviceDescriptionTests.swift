import Foundation
import Testing

@testable import PlaybackDomain

@Suite("Device descriptions")
struct DeviceDescriptionTests {
    private static let lgUDN = "uuid:df4b8fe2-ce6c-aedf-b767-4326f358cb39"
    private static let lgControlPath =
        "/AVTransport/df4b8fe2-ce6c-aedf-b767-4326f358cb39/control.xml"

    private func document(urlBase: String? = nil, device: String) -> Data {
        Data(
            """
            <?xml version="1.0" encoding="utf-8"?>
            <root xmlns="urn:schemas-upnp-org:device-1-0" \
            xmlns:dlna="urn:schemas-dlna-org:device-1-0">
              <specVersion><major>1</major><minor>0</minor></specVersion>
              \(urlBase.map { "<URLBase>\($0)</URLBase>" } ?? "")
              \(device)
            </root>
            """.utf8
        )
    }

    private func device(
        _ type: String,
        name: String,
        udn: String,
        services: [(type: String, control: String)] = [],
        nested: [String] = []
    ) -> String {
        let serviceList = services.map {
            """
            <service>
              <serviceType>\($0.type)</serviceType>
              <controlURL>\($0.control)</controlURL>
            </service>
            """
        }
        return """
            <device>
              <deviceType>\(type)</deviceType>
              <friendlyName>\(name)</friendlyName>
              <dlna:X_DLNADOC>DMR-1.50</dlna:X_DLNADOC>
              <UDN>\(udn)</UDN>
              <serviceList>\(serviceList.joined())</serviceList>
              \(nested.isEmpty ? "" : "<deviceList>\(nested.joined())</deviceList>")
            </device>
            """
    }

    /// The LG webOS TV's renderer: its AVTransport sits among other services, at a path
    /// relative to its description.
    private var lgRenderer: String {
        device(
            "urn:schemas-upnp-org:device:MediaRenderer:1",
            name: "[LG] webOS TV LK5700PUA",
            udn: Self.lgUDN,
            services: [
                (
                    "urn:schemas-upnp-org:service:RenderingControl:1",
                    "/RenderingControl/control.xml"
                ),
                (
                    "urn:schemas-upnp-org:service:ConnectionManager:1",
                    "/ConnectionManager/control.xml"
                ),
                ("urn:schemas-upnp-org:service:AVTransport:1", Self.lgControlPath),
            ]
        )
    }

    @Test("Resolves a relative control URL against the description's location")
    func relativeToLocation() throws {
        let location = try #require(URL(string: "http://192.168.7.27:1842/"))
        let renderer = MediaRenderer(
            deviceDescription: document(device: lgRenderer),
            location: location
        )
        #expect(
            renderer
                == MediaRenderer(
                    id: Self.lgUDN,
                    name: "[LG] webOS TV LK5700PUA",
                    controlURL: try #require(
                        URL(string: "http://192.168.7.27:1842" + Self.lgControlPath)
                    )
                )
        )
    }

    @Test("Resolves the control URL against URLBase when the description has one")
    func relativeToURLBase() throws {
        let location = try #require(URL(string: "http://192.168.7.27:9000/description.xml"))
        let renderer = MediaRenderer(
            deviceDescription: document(urlBase: "http://192.168.7.27:1842/", device: lgRenderer),
            location: location
        )
        #expect(
            renderer?.controlURL == URL(string: "http://192.168.7.27:1842" + Self.lgControlPath)
        )
    }

    @Test("Finds a renderer nested in another device's deviceList")
    func nested() throws {
        let renderer = device(
            "urn:schemas-upnp-org:device:MediaRenderer:2",
            name: "Receiver",
            udn: "uuid:renderer",
            services: [("urn:schemas-upnp-org:service:AVTransport:2", "AVTransport/control")]
        )
        let root = device(
            "urn:schemas-upnp-org:device:Basic:1",
            name: "Receiver hub",
            udn: "uuid:hub",
            nested: [renderer]
        )
        let location = try #require(URL(string: "http://10.0.0.5:8080/upnp/description.xml"))
        let found = MediaRenderer(deviceDescription: document(device: root), location: location)
        #expect(found?.id == "uuid:renderer")
        #expect(found?.name == "Receiver")
        #expect(found?.controlURL == URL(string: "http://10.0.0.5:8080/upnp/AVTransport/control"))
    }

    @Test("Reads no renderer from another kind of device, as the LG TV's other root devices")
    func otherDevice() throws {
        let secondScreen = device(
            "urn:schemas-upnp-org:device:Basic:1",
            name: "[LG] webOS TV LK5700PUA",
            udn: "uuid:second-screen",
            services: [("urn:lge-com:service:webos-second-screen:1", "/second-screen/control")]
        )
        let location = try #require(URL(string: "http://192.168.7.27:1356/"))
        #expect(
            MediaRenderer(deviceDescription: document(device: secondScreen), location: location)
                == nil
        )
    }

    @Test("Reads no renderer from a renderer without an AVTransport service")
    func noAVTransport() throws {
        let renderer = device(
            "urn:schemas-upnp-org:device:MediaRenderer:1",
            name: "Speaker",
            udn: "uuid:speaker",
            services: [("urn:schemas-upnp-org:service:RenderingControl:1", "/rc/control")]
        )
        let location = try #require(URL(string: "http://10.0.0.6/"))
        #expect(
            MediaRenderer(deviceDescription: document(device: renderer), location: location) == nil
        )
    }

    @Test("Reads no renderer from a document that isn't XML")
    func notXML() throws {
        let location = try #require(URL(string: "http://10.0.0.6/"))
        #expect(
            MediaRenderer(deviceDescription: Data("<root><device>".utf8), location: location) == nil
        )
    }
}
