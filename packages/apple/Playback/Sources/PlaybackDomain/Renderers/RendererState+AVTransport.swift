import Foundation

extension RendererState {
    /// Reads a renderer's answers to ``AVTransportRequest/transportInfo`` and
    /// ``AVTransportRequest/positionInfo``; nil when either isn't the response it asked for.
    ///
    /// Renderers answer `NOT_IMPLEMENTED` or nothing for values they don't track, which read as
    /// nil, and a duration of zero before they know the media's length.
    public init?(transportInfo: Data, positionInfo: Data) {
        guard
            let transportState = XMLTree(parsing: transportInfo)?
                .first(named: "GetTransportInfoResponse")?
                .text(of: "CurrentTransportState"),
            let activity = Activity(transportState: transportState),
            let position = XMLTree(parsing: positionInfo)?.first(named: "GetPositionInfoResponse")
        else { return nil }
        let duration = position.text(of: "TrackDuration").flatMap(UPnPTime.seconds(from:))
        self.init(
            activity: activity,
            media: position.text(of: "TrackURI").flatMap(Self.media),
            position: position.text(of: "RelTime").flatMap(UPnPTime.seconds(from:)),
            duration: duration == 0 ? nil : duration
        )
    }

    /// A track URI as a URL; `NOT_IMPLEMENTED` and other words without a scheme aren't one.
    private static func media(_ trackURI: String) -> URL? {
        guard let url = URL(string: trackURI), url.scheme != nil else { return nil }
        return url
    }
}

extension RendererState.Activity {
    /// `PAUSED_RECORDING` reads as paused: the renderer has stopped advancing either way.
    init?(transportState: String) {
        switch transportState {
        case "PLAYING": self = .playing
        case "TRANSITIONING": self = .transitioning
        case "PAUSED_PLAYBACK", "PAUSED_RECORDING": self = .paused
        case "STOPPED": self = .stopped
        case "NO_MEDIA_PRESENT": self = .noMedia
        default: return nil
        }
    }
}
