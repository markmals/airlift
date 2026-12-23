import AVFoundation
import LatestTask
import Observation
import PlaybackDomain

/// The state of Airlift's player window: which video is open and whether it plays.
///
/// The model never plays a file directly. It publishes the file through a ``MediaPublisher``
/// and plays the published URL, so when the person picks an AirPlay receiver, AVFoundation hands
/// the receiver a URL it can fetch rather than media stored on this Mac, which receivers such as
/// Samsung TVs refuse.
@MainActor
@Observable
public final class PlaybackModel {
    /// The player the window's player view shows; AirPlay routes it.
    public let player = AVPlayer()
    /// The open video, or nil before the first one.
    public private(set) var video: Video?
    public private(set) var status: PlaybackStatus = .idle

    @ObservationIgnored private let publisher: any MediaPublisher
    @ObservationIgnored private let latestPublish = LatestTask<URL>()
    @ObservationIgnored private var publishedURL: URL?
    @ObservationIgnored private var itemStatus: NSKeyValueObservation?

    public init(publisher: any MediaPublisher) {
        self.publisher = publisher
    }

    /// The open video's name, for the window title.
    public var title: String? { video?.title }

    /// What went wrong, for a banner; nil unless the last open or playback failed.
    public var failureMessage: String? {
        if case .failed(let message) = status { message } else { nil }
    }

    /// Opens `file` in place of the current video: publishes it, then plays the published URL.
    /// Opening another video before this one is published supersedes it.
    public func open(_ file: URL) {
        video = Video(file: file)
        status = .publishing
        player.replaceCurrentItem(with: nil)
        latestPublish.run { [publisher] in
            let url = try await publisher.publish(file)
            // A superseded open never delivers its URL, so it withdraws the URL itself.
            if Task.isCancelled {
                publisher.withdraw(url)
                throw CancellationError()
            }
            return url
        } completion: { [weak self] result in
            self?.finishPublishing(result)
        }
    }

    private func finishPublishing(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            if let publishedURL { publisher.withdraw(publishedURL) }
            publishedURL = url
            play(url)
            status = .playing
        case .failure(let error):
            status = .failed(error.localizedDescription)
        }
    }

    private func play(_ url: URL) {
        let item = AVPlayerItem(url: url)
        let id = ObjectIdentifier(item)
        itemStatus = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let message = item.error?.localizedDescription ?? "The video couldn't be played."
            Task { @MainActor in self?.itemFailed(id, message: message) }
        }
        player.replaceCurrentItem(with: item)
        player.play()
    }

    private func itemFailed(_ id: ObjectIdentifier, message: String) {
        // A replaced item's late failure says nothing about the open video.
        guard player.currentItem.map(ObjectIdentifier.init) == id else { return }
        status = .failed(message)
    }
}

/// Where a ``PlaybackModel``'s video stands.
public enum PlaybackStatus: Equatable, Sendable {
    /// No video has been opened.
    case idle
    /// The video is being published on the network.
    case publishing
    /// The player has the published URL.
    case playing
    /// Publishing or playback failed with this description.
    case failed(String)
}
