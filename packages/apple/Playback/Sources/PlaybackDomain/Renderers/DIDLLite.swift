import Foundation

/// The DIDL-Lite metadata that SetAVTransportURI carries, describing the media as one video.
enum DIDLLite {
    /// `DLNA.ORG_OP=01` says the server answers byte ranges, so the renderer may seek: LG TVs
    /// handed a bare `http-get:*:video/mp4:*` play the video but ignore every Seek. The flags
    /// mark a streamed DLNA 1.5 transfer.
    static let transferParameters =
        "DLNA.ORG_OP=01;DLNA.ORG_CI=0;DLNA.ORG_FLAGS=01700000000000000000000000000000"

    static func videoItem(_ media: URL, title: String, mimeType: String) -> String {
        let protocolInfo = "http-get:*:\(mimeType):\(transferParameters)"
        return """
            <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" \
            xmlns:dc="http://purl.org/dc/elements/1.1/" \
            xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">\
            <item id="0" parentID="-1" restricted="1">\
            <dc:title>\(title.xmlEscaped)</dc:title>\
            <upnp:class>object.item.videoItem</upnp:class>\
            <res protocolInfo="\(protocolInfo.xmlEscaped)">\(media.absoluteString.xmlEscaped)</res>\
            </item></DIDL-Lite>
            """
    }
}
