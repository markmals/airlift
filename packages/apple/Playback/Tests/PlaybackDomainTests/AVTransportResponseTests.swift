import Foundation
import Testing

@testable import PlaybackDomain

@Suite("AVTransport responses")
struct AVTransportResponseTests {
    private func envelope(_ body: String) -> Data {
        Data(
            """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" \
            s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">\
            <s:Body>\(body)</s:Body></s:Envelope>
            """.utf8
        )
    }

    private func transportInfo(_ state: String) -> Data {
        envelope(
            """
            <u:GetTransportInfoResponse xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">\
            <CurrentTransportState>\(state)</CurrentTransportState>\
            <CurrentTransportStatus>OK</CurrentTransportStatus><CurrentSpeed>1</CurrentSpeed>\
            </u:GetTransportInfoResponse>
            """
        )
    }

    private func positionInfo(uri: String, relTime: String, duration: String) -> Data {
        envelope(
            """
            <u:GetPositionInfoResponse xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">\
            <Track>1</Track><TrackDuration>\(duration)</TrackDuration>\
            <TrackMetaData>NOT_IMPLEMENTED</TrackMetaData><TrackURI>\(uri)</TrackURI>\
            <RelTime>\(relTime)</RelTime><AbsTime>NOT_IMPLEMENTED</AbsTime>\
            <RelCount>2147483647</RelCount><AbsCount>2147483647</AbsCount>\
            </u:GetPositionInfoResponse>
            """
        )
    }

    private var somePosition: Data {
        positionInfo(uri: "", relTime: "0:00:00", duration: "0:00:00")
    }

    @Test(
        "Maps transport states to activities",
        arguments: [
            ("PLAYING", .playing), ("TRANSITIONING", .transitioning),
            ("PAUSED_PLAYBACK", .paused), ("PAUSED_RECORDING", .paused), ("STOPPED", .stopped),
            ("NO_MEDIA_PRESENT", .noMedia),
        ] as [(String, RendererState.Activity)]
    )
    func activity(state: String, activity: RendererState.Activity) {
        let read = RendererState(transportInfo: transportInfo(state), positionInfo: somePosition)
        #expect(read?.activity == activity)
    }

    @Test("Reads the media, the time in it and its length")
    func position() throws {
        let state = RendererState(
            transportInfo: transportInfo("PLAYING"),
            positionInfo: positionInfo(
                uri: "http://192.168.1.216:52311/media/T/Dig%20-%20S01E02.mp4?a=1&amp;b=2",
                relTime: "00:37:07",
                duration: "0:42:10.250"
            )
        )
        #expect(
            state
                == RendererState(
                    activity: .playing,
                    media: URL(
                        string: "http://192.168.1.216:52311/media/T/Dig%20-%20S01E02.mp4?a=1&b=2"
                    ),
                    position: 2227,
                    duration: 2530.25
                )
        )
    }

    @Test("Reads values a renderer doesn't track, and a zero duration, as unknown")
    func unknownPosition() {
        let state = RendererState(
            transportInfo: transportInfo("NO_MEDIA_PRESENT"),
            positionInfo: positionInfo(uri: "NOT_IMPLEMENTED", relTime: "", duration: "0:00:00")
        )
        #expect(
            state == RendererState(activity: .noMedia, media: nil, position: nil, duration: nil)
        )
    }

    @Test(
        "Reads no state from an unknown transport state or an answer that isn't the one asked for"
    )
    func unreadable() {
        #expect(
            RendererState(transportInfo: transportInfo("RECORDING"), positionInfo: somePosition)
                == nil
        )
        #expect(RendererState(transportInfo: somePosition, positionInfo: somePosition) == nil)
        #expect(
            RendererState(
                transportInfo: transportInfo("PLAYING"),
                positionInfo: Data("<html>".utf8)
            )
                == nil
        )
    }

    @Test("Reads a UPnP error from a fault")
    func fault() throws {
        let body = envelope(
            """
            <s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring>\
            <detail><UPnPError xmlns="urn:schemas-upnp-org:control-1-0">\
            <errorCode>701</errorCode><errorDescription>Transition not available</errorDescription>\
            </UPnPError></detail></s:Fault>
            """
        )
        let fault = try #require(UPnPFault(body))
        #expect(fault.code == 701)
        #expect(fault.message == "Transition not available")
    }

    @Test("Falls back to the fault string when a fault carries no UPnP error")
    func soapFault() throws {
        let body = envelope(
            "<s:Fault><faultcode>s:Client</faultcode><faultstring>Invalid Action</faultstring></s:Fault>"
        )
        let fault = try #require(UPnPFault(body))
        #expect(fault.code == nil)
        #expect(fault.message == "Invalid Action")
    }

    @Test("Finds no fault in a successful response")
    func noFault() {
        #expect(UPnPFault(transportInfo("PLAYING")) == nil)
    }
}
