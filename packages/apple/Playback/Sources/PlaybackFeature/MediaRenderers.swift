import Foundation
import PlaybackDomain

/// Finds DLNA renderers, such as TVs without AirPlay, on the local network and controls what
/// they play. The composition root chooses the implementation.
///
/// A renderer fetches the media itself, so it is handed a URL a ``MediaPublisher`` returned.
/// Every operation throws an error whose description a person can read when the network or the
/// renderer refuses it.
public protocol MediaRenderers: Sendable {
    /// Searches the local network and returns the renderers that answered within a few seconds,
    /// sorted by name.
    func search() async throws -> [MediaRenderer]

    /// Hands `media` to `renderer` in place of whatever it holds, titled `title`. The renderer
    /// doesn't start playing until ``play(on:)``.
    func load(_ media: URL, title: String, on renderer: MediaRenderer) async throws

    func play(on renderer: MediaRenderer) async throws

    func pause(on renderer: MediaRenderer) async throws

    /// Moves `renderer` to `time`, in seconds, in the media it holds.
    func seek(to time: TimeInterval, on renderer: MediaRenderer) async throws

    /// Stops `renderer` playing, ending its hold on the media.
    func stop(on renderer: MediaRenderer) async throws

    /// What `renderer` is doing now.
    func state(of renderer: MediaRenderer) async throws -> RendererState
}
