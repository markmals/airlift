import AVFoundation
import AirliftCore
import Observation

/// Plays a local video through Airlift's media server rather than from the file, so an
/// AirPlay receiver that won't accept media from the Mac can fetch it by URL instead.
@MainActor
@Observable
final class PlaybackModel {
    let player = AVPlayer()
    private(set) var title: String?
    private(set) var failure: String?
    var isChoosingFile = false

    private let catalog = MediaCatalog()
    private let server: Task<MediaServer, any Error>
    private var publishedURL: URL?
    private var statusObservation: NSKeyValueObservation?

    init() {
        let catalog = catalog
        server = Task { try await MediaServer.start(serving: catalog) }
    }

    func open(_ fileURL: URL) {
        Task { await play(fileURL) }
    }

    func reportOpenFailure(_ error: any Error) {
        failure = error.localizedDescription
    }

    private func play(_ fileURL: URL) async {
        failure = nil
        let server: MediaServer
        do {
            server = try await self.server.value
        } catch {
            failure = "Airlift couldn't start its media server: \(error.localizedDescription)"
            return
        }
        guard let host = LANAddress.current() else {
            failure = "Connect this Mac to Wi-Fi or Ethernet so your TV can reach it."
            return
        }

        if let publishedURL {
            catalog.withdraw(publishedURL)
        }
        // An IPv4 address and a port always form a valid URL.
        let origin = URL(string: "http://\(host):\(server.port)")!
        let url = catalog.publish(fileURL, origin: origin)
        publishedURL = url

        let item = AVPlayerItem(url: url)
        observeStatus(of: item)
        player.replaceCurrentItem(with: item)
        title = fileURL.deletingPathExtension().lastPathComponent
        player.play()
    }

    private func observeStatus(of item: AVPlayerItem) {
        statusObservation = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let message = item.error?.localizedDescription ?? "The video couldn't be played."
            Task { @MainActor in self?.failure = message }
        }
    }
}
