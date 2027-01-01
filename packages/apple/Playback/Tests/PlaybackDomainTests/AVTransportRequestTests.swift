import Foundation
import Testing

@testable import PlaybackDomain

@Suite("AVTransport requests")
struct AVTransportRequestTests {
    /// The text of the first element called `name`, whatever its namespace prefix.
    private func text(of name: String, in xml: Data) throws -> String? {
        try XMLDocument(data: xml).nodes(forXPath: "//*[local-name()='\(name)']").first?
            .stringValue
    }

    @Test("Names the action in SOAPACTION and the envelope, addressing instance 0")
    func play() throws {
        let request = AVTransportRequest.play
        #expect(request.soapAction == "\"urn:schemas-upnp-org:service:AVTransport:1#Play\"")
        #expect(AVTransportRequest.contentType == "text/xml; charset=\"utf-8\"")

        let envelope = try XMLDocument(data: request.body)
        let action = try #require(
            try envelope.nodes(forXPath: "/*[local-name()='Envelope']/*[local-name()='Body']/*")
                .first as? XMLElement
        )
        #expect(action.localName == "Play")
        #expect(action.uri == "urn:schemas-upnp-org:service:AVTransport:1")
        #expect(try text(of: "InstanceID", in: request.body) == "0")
        #expect(try text(of: "Speed", in: request.body) == "1")
    }

    @Test("Seeks to a relative time as H:MM:SS")
    func seek() throws {
        let request = AVTransportRequest.seek(to: 1200.4)
        #expect(request.action == "Seek")
        #expect(try text(of: "Unit", in: request.body) == "REL_TIME")
        #expect(try text(of: "Target", in: request.body) == "0:20:00")
    }

    @Test("Loads the URL with DIDL-Lite metadata that lets the renderer seek")
    func load() throws {
        let media = try #require(
            URL(string: "http://192.168.1.216:52311/media/T/Tom%20&%20Jerry.mov")
        )
        let title = "Tom & Jerry <\"Pilot\">"
        let request = AVTransportRequest.load(media, title: title, mimeType: "video/quicktime")
        #expect(request.soapAction.hasSuffix("#SetAVTransportURI\""))
        #expect(try text(of: "CurrentURI", in: request.body) == media.absoluteString)

        let metadata = try #require(try text(of: "CurrentURIMetaData", in: request.body))
        let didl = try XMLDocument(xmlString: metadata)
        let item = try #require(didl.rootElement()?.elements(forName: "item").first)
        #expect(item.elements(forName: "dc:title").first?.stringValue == title)
        #expect(item.elements(forName: "upnp:class").first?.stringValue == "object.item.videoItem")
        let resource = try #require(item.elements(forName: "res").first)
        #expect(resource.stringValue == media.absoluteString)
        #expect(
            resource.attribute(forName: "protocolInfo")?.stringValue
                == "http-get:*:video/quicktime:DLNA.ORG_OP=01;DLNA.ORG_CI=0;"
                + "DLNA.ORG_FLAGS=01700000000000000000000000000000"
        )
    }

    @Test("Escapes the title once in the DIDL-Lite and again in the envelope")
    func escapesTwice() throws {
        let media = try #require(URL(string: "http://192.168.1.216:52311/media/T/clip.mp4"))
        let request = AVTransportRequest.load(media, title: "A & <B>", mimeType: "video/mp4")
        let body = String(decoding: request.body, as: UTF8.self)
        #expect(body.contains("&lt;dc:title&gt;A &amp;amp; &amp;lt;B&amp;gt;&lt;/dc:title&gt;"))
        #expect(!body.contains("<dc:title>"))
    }
}
