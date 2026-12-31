import Foundation
import PlaybackDomain
import Testing

@testable import PlaybackServices

/// Searches and controls a fake renderer over loopback: an SSDP responder on a 127.0.0.1 UDP
/// socket points at the fake's HTTP server, which describes devices and answers SOAP.
@Suite("DLNA renderers", .timeLimit(.minutes(1)))
struct DLNARenderersTests {
    private let fake: FakeRenderer
    private let renderers = DLNARenderers()
    private let livingRoom: MediaRenderer

    init() async throws {
        fake = try await FakeRenderer()
        livingRoom = MediaRenderer(
            id: "uuid:living-room",
            name: "Living Room TV",
            controlURL: fake.url("/AVTransport/living-room/control.xml")
        )
    }

    private static func description(type: String, name: String, udn: String, service: String)
        -> String
    {
        """
        <?xml version="1.0"?>
        <root xmlns="urn:schemas-upnp-org:device-1-0"><device>\
        <deviceType>\(type)</deviceType><friendlyName>\(name)</friendlyName><UDN>\(udn)</UDN>\
        <serviceList><service>\(service)</service></serviceList>\
        </device></root>
        """
    }

    private static func renderer(name: String, udn: String, controlURL: String) -> String {
        description(
            type: "urn:schemas-upnp-org:device:MediaRenderer:1",
            name: name,
            udn: udn,
            service: "<serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>"
                + "<controlURL>\(controlURL)</controlURL>"
        )
    }

    @Test("A search finds each renderer once, sorted by name, and ignores other devices")
    func search() async throws {
        let livingRoomDescription = Self.renderer(
            name: "Living Room TV",
            udn: "uuid:living-room",
            controlURL: "/AVTransport/living-room/control.xml"
        )
        fake.describe("/living-room.xml", as: livingRoomDescription)
        // The same device at a second location, as a TV on two interfaces answers.
        fake.describe("/living-room-again.xml", as: livingRoomDescription)
        fake.describe(
            "/bedroom.xml",
            as: Self.renderer(
                name: "Bedroom TV",
                udn: "uuid:bedroom",
                controlURL: "AVTransport/bedroom/control.xml"
            )
        )
        fake.describe(
            "/second-screen.xml",
            as: Self.description(
                type: "urn:schemas-upnp-org:device:Basic:1",
                name: "Living Room TV",
                udn: "uuid:second-screen",
                service: "<serviceType>urn:lge-com:service:webos-second-screen:1</serviceType>"
                    + "<controlURL>/second-screen</controlURL>"
            )
        )
        let paths = [
            "/living-room.xml", "/living-room-again.xml", "/bedroom.xml", "/second-screen.xml",
            "/missing.xml",
        ]
        let responder = try FakeSSDPResponder(answeringWith: paths.map(fake.url))
        let searching = DLNARenderers(
            searchingAt: "127.0.0.1",
            port: responder.port,
            listeningFor: .milliseconds(800)
        )

        let found = try await searching.search()

        let bedroom = MediaRenderer(
            id: "uuid:bedroom",
            name: "Bedroom TV",
            controlURL: fake.url("/AVTransport/bedroom/control.xml")
        )
        #expect(found == [bedroom, livingRoom])
        let search = try #require(responder.receivedSearches.first)
        #expect(search.hasPrefix("M-SEARCH * HTTP/1.1\r\n"))
        #expect(search.contains("ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n"))
        // Every search is answered again, but each location is described once.
        #expect(fake.fetchedDescriptions.sorted() == paths.sorted())
    }

    @Test("Cancelling a search ends it without waiting out its window")
    func cancelledSearch() async throws {
        let responder = try FakeSSDPResponder(answeringWith: [])
        let searching = DLNARenderers(
            searchingAt: "127.0.0.1",
            port: responder.port,
            listeningFor: .seconds(30)
        )
        let started = ContinuousClock.now
        let search = Task { try await searching.search() }

        search.cancel()

        await #expect(throws: CancellationError.self) { try await search.value }
        // Generous next to the 100 ms the search loop waits at most between checks, and far
        // short of the window.
        #expect(ContinuousClock.now - started < .seconds(10))
    }

    @Test("Loading hands over the URL with metadata that lets the TV seek, the title escaped")
    func load() async throws {
        let media = try #require(
            URL(string: "http://192.168.1.216:52311/media/T/Tom%20&%20Jerry.mov")
        )
        let title = "Tom & Jerry <\"Pilot\">"

        try await renderers.load(media, title: title, on: livingRoom)

        let request = try #require(fake.controlRequests.last)
        #expect(request.path == "/AVTransport/living-room/control.xml")
        #expect(
            request.soapAction
                == "\"urn:schemas-upnp-org:service:AVTransport:1#SetAVTransportURI\""
        )
        #expect(request.contentType == "text/xml; charset=\"utf-8\"")
        #expect(try request.text(of: "CurrentURI") == media.absoluteString)
        let metadata = try #require(try request.text(of: "CurrentURIMetaData"))
        let didl = try XMLDocument(xmlString: metadata)
        #expect(try didl.nodes(forXPath: "//*[local-name()='title']").first?.stringValue == title)
        let resource = try #require(
            try didl.nodes(forXPath: "//*[local-name()='res']").first as? XMLElement
        )
        #expect(resource.stringValue == media.absoluteString)
        #expect(
            resource.attribute(forName: "protocolInfo")?.stringValue
                == "http-get:*:video/quicktime:DLNA.ORG_OP=01;DLNA.ORG_CI=0;"
                + "DLNA.ORG_FLAGS=01700000000000000000000000000000"
        )
    }

    @Test("Seeking sends a relative time as H:MM:SS")
    func seek() async throws {
        try await renderers.seek(to: 3725, on: livingRoom)

        let request = try #require(fake.controlRequests.last)
        #expect(request.action == "Seek")
        #expect(try request.text(of: "InstanceID") == "0")
        #expect(try request.text(of: "Unit") == "REL_TIME")
        #expect(try request.text(of: "Target") == "1:02:05")
    }

    @Test("The state combines what the renderer reports about its transport and position")
    func state() async throws {
        let media = "http://192.168.1.216:52311/media/T/clip.mp4"
        fake.answer(
            "GetTransportInfo",
            body: FakeRenderer.envelope(
                "<u:GetTransportInfoResponse xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
                    + "<CurrentTransportState>PAUSED_PLAYBACK</CurrentTransportState>"
                    + "<CurrentTransportStatus>OK</CurrentTransportStatus>"
                    + "</u:GetTransportInfoResponse>"
            )
        )
        fake.answer(
            "GetPositionInfo",
            body: FakeRenderer.envelope(
                "<u:GetPositionInfoResponse xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
                    + "<TrackDuration>0:42:10</TrackDuration><TrackURI>\(media)</TrackURI>"
                    + "<RelTime>0:20:00</RelTime><AbsTime>NOT_IMPLEMENTED</AbsTime>"
                    + "</u:GetPositionInfoResponse>"
            )
        )

        let state = try await renderers.state(of: livingRoom)

        #expect(
            state
                == RendererState(
                    activity: .paused,
                    media: URL(string: media),
                    position: 1200,
                    duration: 2530
                )
        )
        #expect(fake.controlRequests.map(\.action) == ["GetTransportInfo", "GetPositionInfo"])
    }

    @Test("A renderer's refusal surfaces in its own words")
    func fault() async throws {
        fake.answer(
            "Play",
            status: 500,
            body: FakeRenderer.envelope(
                "<s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring>"
                    + "<detail><UPnPError xmlns=\"urn:schemas-upnp-org:control-1-0\">"
                    + "<errorCode>701</errorCode>"
                    + "<errorDescription>Transition not available</errorDescription>"
                    + "</UPnPError></detail></s:Fault>"
            )
        )

        let error = await #expect(throws: RendererError.self) {
            try await renderers.play(on: livingRoom)
        }

        #expect(
            error
                == .refused(
                    renderer: "Living Room TV",
                    code: 701,
                    reason: "Transition not available"
                )
        )
        #expect(
            error?.localizedDescription
                == "Living Room TV refused the request: Transition not available (UPnP error 701)."
        )
    }

    @Test("A renderer too busy for new media is stopped and asked again, and its refusal surfaces")
    func busyRenderer() async throws {
        fake.answer(
            "SetAVTransportURI",
            status: 500,
            body: FakeRenderer.envelope(
                "<s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring>"
                    + "<detail><UPnPError xmlns=\"urn:schemas-upnp-org:control-1-0\">"
                    + "<errorCode>701</errorCode>"
                    + "<errorDescription>Transition not available</errorDescription>"
                    + "</UPnPError></detail></s:Fault>"
            )
        )
        let media = try #require(URL(string: "http://192.168.1.216:52311/media/t/clip.mp4"))

        await #expect(throws: RendererError.self) {
            try await renderers.load(media, title: "Clip", on: livingRoom)
        }

        #expect(
            fake.controlRequests.map(\.action) == [
                "SetAVTransportURI", "Stop", "SetAVTransportURI",
            ]
        )
    }

    @Test("A state answer that isn't a SOAP response surfaces as unreadable")
    func unreadable() async throws {
        fake.answer("GetTransportInfo", body: "<html><body>Hello</body></html>")

        await #expect(throws: RendererError.unreadableResponse(renderer: "Living Room TV")) {
            try await renderers.state(of: livingRoom)
        }
    }
}
