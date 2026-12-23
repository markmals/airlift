import Foundation
import Synchronization

/// The files the server publishes, each at an unguessable URL.
///
/// Only published files are reachable, and only by their exact token; the server lists
/// nothing, so other devices on the network can't browse the Mac.
public final class MediaCatalog: Sendable {
    private static let root = "media"
    private let files = Mutex<[String: URL]>([:])

    public init() {}

    /// Publishes a local file and returns the URL it is served at under `origin`, e.g.
    /// `http://192.168.1.216:52311/media/<token>/Dig%20-%20S01E02.mp4`. The file name stays
    /// in the URL so players can tell the container from its extension.
    public func publish(_ fileURL: URL, origin: URL) -> URL {
        let token = UUID().uuidString
        files.withLock { $0[token] = fileURL }
        return origin.appending(components: Self.root, token, fileURL.lastPathComponent)
    }

    /// Stops serving a URL that `publish` returned.
    public func withdraw(_ publishedURL: URL) {
        guard let token = Self.token(in: publishedURL.path(percentEncoded: true)) else { return }
        _ = files.withLock { $0.removeValue(forKey: token) }
    }

    /// The local file a request path names, if it is still published.
    public func file(at requestPath: String) -> URL? {
        guard let token = Self.token(in: requestPath) else { return nil }
        return files.withLock { $0[token] }
    }

    /// The token in `/media/<token>/<file name>`.
    private static func token(in path: String) -> String? {
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count == 4, segments[0].isEmpty, segments[1] == root else { return nil }
        return String(segments[2])
    }
}
