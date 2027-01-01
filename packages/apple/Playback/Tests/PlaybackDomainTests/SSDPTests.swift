import Foundation
import Testing

@testable import PlaybackDomain

@Suite("SSDP")
struct SSDPTests {
    private func response(_ text: String) -> SSDPResponse? {
        SSDPResponse(Data(text.utf8))
    }

    @Test("The search asks the multicast group for media renderers")
    func search() {
        let expected =
            "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\n"
            + "MX: 2\r\nST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n"
        #expect(String(decoding: SSDP.mediaRendererSearch, as: UTF8.self) == expected)
    }

    @Test("Reads an LG TV's answer")
    func readsAnswer() throws {
        let answer = try #require(
            response(
                "HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=1800\r\nEXT:\r\n"
                    + "LOCATION: http://192.168.7.27:1842/\r\n"
                    + "SERVER: Linux/i686 UPnP/1,0 DLNADOC/1.50 LGE WebOS TV/Version 0.9\r\n"
                    + "ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n"
                    + "USN: uuid:df4b8fe2-ce6c-aedf-b767-4326f358cb39::"
                    + "urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n"
            )
        )
        #expect(answer.location == URL(string: "http://192.168.7.27:1842/"))
        #expect(answer.searchTarget == "urn:schemas-upnp-org:device:MediaRenderer:1")
        #expect(
            answer.uniqueServiceName
                == "uuid:df4b8fe2-ce6c-aedf-b767-4326f358cb39::"
                + "urn:schemas-upnp-org:device:MediaRenderer:1"
        )
    }

    @Test("Matches header names case-insensitively and accepts bare newlines")
    func lenient() throws {
        let answer = try #require(
            response(
                "HTTP/1.1 200 OK\nLocation:http://10.0.0.5:8080/desc.xml\nst: upnp:rootdevice\n"
            )
        )
        #expect(answer.location == URL(string: "http://10.0.0.5:8080/desc.xml"))
        #expect(answer.searchTarget == "upnp:rootdevice")
        #expect(answer.uniqueServiceName == nil)
    }

    @Test(
        "Ignores datagrams that aren't successful answers with a description URL",
        arguments: [
            "HTTP/1.1 404 Not Found\r\nLOCATION: http://10.0.0.5/\r\n\r\n",
            "NOTIFY * HTTP/1.1\r\nLOCATION: http://10.0.0.5/\r\nNTS: ssdp:alive\r\n\r\n",
            "HTTP/1.1 200 OK\r\nST: upnp:rootdevice\r\n\r\n",
            "HTTP/1.1 200 OK\r\nLOCATION: file:///etc/passwd\r\n\r\n",
            "HTTP/1.1 200 OK\r\nLOCATION: not a url\r\n\r\n",
        ]
    )
    func ignores(text: String) {
        #expect(response(text) == nil)
    }
}
