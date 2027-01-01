import Foundation
import PlaybackDomain
import PlaybackFeature
import UniformTypeIdentifiers
import os

/// Finds DLNA renderers with an SSDP search and controls them through their UPnP AVTransport
/// service, handing them URLs to fetch.
public final class DLNARenderers: MediaRenderers {
    /// Descriptions are small and come from the local network; a device that takes longer than
    /// this to describe itself won't answer control requests either.
    private static let descriptionTimeout: TimeInterval = 3
    /// Generous because LG TVs have taken more than eight seconds to answer Play.
    private static let controlTimeout: TimeInterval = 15
    private static let log = Logger(subsystem: "me.malstrom.airlift", category: "renderers")
    /// The UPnP error a renderer gives for an action its current state doesn't allow.
    private static let transitionNotAvailable = 701

    private let searcher: SSDPSearcher
    private let session = URLSession(configuration: .ephemeral)

    /// Searches the SSDP multicast group and listens three seconds for answers: devices wait up
    /// to two before answering, and the last search goes out half a second in.
    public convenience init() {
        self.init(searchingAt: SSDP.groupAddress, port: SSDP.port, listeningFor: .seconds(3))
    }

    /// Aims the search at `host` and `port`, such as a responder on loopback, listening for
    /// `window`.
    init(searchingAt host: String, port: UInt16, listeningFor window: Duration) {
        searcher = SSDPSearcher(host: host, port: port, window: window)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    public func search() async throws -> [MediaRenderer] {
        let locations = try await searcher.locations()
        let described = await withTaskGroup(of: MediaRenderer?.self) { group in
            for location in locations {
                group.addTask { await self.renderer(describedAt: location) }
            }
            return await group.reduce(into: [MediaRenderer]()) { found, renderer in
                if let renderer { found.append(renderer) }
            }
        }
        // Cancelled fetches read as devices without a renderer, so a cancelled search must not
        // return its partial list.
        try Task.checkCancellation()
        // A device that answers at several locations is still one renderer.
        var seen = Set<String>()
        let renderers = described.filter { seen.insert($0.id).inserted }
        Self.log.notice(
            "found \(renderers.count, privacy: .public) renderers among \(locations.count, privacy: .public) devices that answered"
        )
        return renderers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func load(_ media: URL, title: String, on renderer: MediaRenderer) async throws {
        let mimeType = UTType(filenameExtension: media.pathExtension)?.preferredMIMEType
        let load = AVTransportRequest.load(media, title: title, mimeType: mimeType ?? "video/mp4")
        do {
            try await send(load, to: renderer)
        } catch RendererError.refused(_, code: Self.transitionNotAvailable, _) {
            // An LG TV still busy with other media, such as a video whose server went away,
            // refuses a new one until it stops. If stopping fails too, the retry says why.
            _ = try? await send(.stop, to: renderer)
            try await send(load, to: renderer)
        }
    }

    public func play(on renderer: MediaRenderer) async throws {
        try await send(.play, to: renderer)
    }

    public func pause(on renderer: MediaRenderer) async throws {
        try await send(.pause, to: renderer)
    }

    public func seek(to time: TimeInterval, on renderer: MediaRenderer) async throws {
        try await send(.seek(to: time), to: renderer)
    }

    public func stop(on renderer: MediaRenderer) async throws {
        try await send(.stop, to: renderer)
    }

    public func state(of renderer: MediaRenderer) async throws -> RendererState {
        let transportInfo = try await send(.transportInfo, to: renderer)
        let positionInfo = try await send(.positionInfo, to: renderer)
        guard let state = RendererState(transportInfo: transportInfo, positionInfo: positionInfo)
        else { throw RendererError.unreadableResponse(renderer: renderer.name) }
        return state
    }

    /// The renderer a device's description describes; nil when the device has none or its
    /// description can't be fetched, either of which leaves it out of a search.
    private func renderer(describedAt location: URL) async -> MediaRenderer? {
        let request = URLRequest(url: location, timeoutInterval: Self.descriptionTimeout)
        guard case (let description, let response)? = try? await session.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200,
            let renderer = MediaRenderer(deviceDescription: description, location: location)
        else {
            Self.log.debug("\(location, privacy: .public) describes no renderer")
            return nil
        }
        return renderer
    }

    /// POSTs `action` to `renderer` and returns the body of its successful response.
    @discardableResult
    private func send(_ action: AVTransportRequest, to renderer: MediaRenderer) async throws
        -> Data
    {
        var request = URLRequest(url: renderer.controlURL, timeoutInterval: Self.controlTimeout)
        request.httpMethod = "POST"
        request.setValue(AVTransportRequest.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue(action.soapAction, forHTTPHeaderField: "SOAPACTION")
        request.httpBody = action.body

        let body: Data
        let response: URLResponse
        do {
            (body, response) = try await session.data(for: request)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            Self.log.notice(
                "\(action.action, privacy: .public) failed: \(error.localizedDescription, privacy: .public)"
            )
            throw RendererError(error, renderer: renderer.name)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let refusal = RendererError(refusal: body, status: status, renderer: renderer.name)
            Self.log.notice(
                "\(action.action, privacy: .public) refused: \(refusal.localizedDescription, privacy: .public)"
            )
            throw refusal
        }
        return body
    }
}
