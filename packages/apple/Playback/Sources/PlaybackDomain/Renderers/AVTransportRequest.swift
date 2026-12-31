import Foundation

/// One AVTransport action as the SOAP request a renderer's control URL takes.
///
/// Every action addresses instance 0, the one transport a renderer has unless it records.
public struct AVTransportRequest: Sendable {
    /// Version 1, which every renderer implements; later versions answer it too.
    static let serviceType = "urn:schemas-upnp-org:service:AVTransport:1"
    /// The `Content-Type` UPnP requires of a control request.
    public static let contentType = "text/xml; charset=\"utf-8\""

    /// The action's name, such as `Play`.
    public let action: String
    /// The SOAP envelope to POST.
    public let body: Data

    /// The `SOAPACTION` header value, which names the action to the renderer.
    public var soapAction: String {
        "\"\(Self.serviceType)#\(action)\""
    }

    /// Replaces whatever the renderer holds with `media`, served as `mimeType` and shown as
    /// `title`. The renderer fetches `media` itself.
    public static func load(_ media: URL, title: String, mimeType: String) -> AVTransportRequest {
        AVTransportRequest(
            action: "SetAVTransportURI",
            arguments: [
                ("CurrentURI", media.absoluteString),
                ("CurrentURIMetaData", DIDLLite.videoItem(media, title: title, mimeType: mimeType)),
            ]
        )
    }

    /// Plays at normal speed.
    public static let play = AVTransportRequest(action: "Play", arguments: [("Speed", "1")])
    /// Pauses, keeping the media and the place in it.
    public static let pause = AVTransportRequest(action: "Pause")
    /// Stops, ending the renderer's hold on the media.
    public static let stop = AVTransportRequest(action: "Stop")

    /// Moves to `time`, in seconds from the start of the media.
    public static func seek(to time: TimeInterval) -> AVTransportRequest {
        AVTransportRequest(
            action: "Seek",
            arguments: [("Unit", "REL_TIME"), ("Target", UPnPTime.string(from: time))]
        )
    }

    /// Asks what the renderer is doing; ``RendererState`` reads the answer.
    public static let transportInfo = AVTransportRequest(action: "GetTransportInfo")
    /// Asks what the renderer holds and where it is in it; ``RendererState`` reads the answer.
    public static let positionInfo = AVTransportRequest(action: "GetPositionInfo")

    private init(action: String, arguments: [(String, String)] = []) {
        self.action = action
        let elements = ([("InstanceID", "0")] + arguments)
            .map { name, value in "<\(name)>\(value.xmlEscaped)</\(name)>" }
            .joined()
        let envelope = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" \
            s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>\
            <u:\(action) xmlns:u="\(Self.serviceType)">\(elements)</u:\(action)>\
            </s:Body></s:Envelope>
            """
        body = Data(envelope.utf8)
    }
}
