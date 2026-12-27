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
    public let player: AVPlayer
    /// The open video, or nil before the first one.
    public private(set) var video: Video?
    public private(set) var status: PlaybackStatus = .idle
    /// How the player moves through the open video; nil unless ``status`` is
    /// ``PlaybackStatus/ready``. It changes only when playback changes course (a play, pause,
    /// rate change, jump in time, or the duration becoming known, including through the player
    /// view's own controls or an AirPlay receiver), never as time passes.
    public private(set) var transport: Transport?

    @ObservationIgnored private let publisher: any MediaPublisher
    @ObservationIgnored private let latestPublish = LatestTask<URL>()
    @ObservationIgnored private var publishedURL: URL?
    @ObservationIgnored private var itemObserver: PlayerItemObserver?
    @ObservationIgnored private let seeker: PlayerSeeker

    public init(publisher: any MediaPublisher) {
        let player = AVPlayer()
        self.player = player
        self.publisher = publisher
        seeker = PlayerSeeker(player: player)
    }

    /// The open video's name, for the window title.
    public var title: String? { video?.title }

    /// What went wrong, for a banner; nil unless the last open or playback failed.
    public var failureMessage: String? {
        if case .failed(let message) = status { message } else { nil }
    }

    /// The player's time in the open video now, in seconds, counting a seek in progress as
    /// landed; 0 with nothing loaded. Reading it isn't observed: it changes continuously, so read
    /// it when needed.
    public var currentTime: TimeInterval { seeker.currentTime }

    // `transport` is set exactly while the video is ready, so the operations check it alone.

    /// Plays the open video. Does nothing unless the video is ready.
    public func play() {
        guard transport != nil else { return }
        player.play()
    }

    /// Pauses the open video. Does nothing unless the video is ready.
    public func pause() {
        guard transport != nil else { return }
        player.pause()
    }

    /// Moves to `time`, in seconds, clamped to the start and, when known, the duration. The
    /// latest seek wins: a newer one abandons a seek still in progress. Does nothing unless the
    /// video is ready.
    public func seek(to time: TimeInterval) {
        guard let transport else { return }
        seeker.seek(to: transport.clamped(time))
    }

    /// Moves by `interval` seconds, back when negative, from ``currentTime``, so quick skips add
    /// up, then clamps like ``seek(to:)``. Does nothing unless the video is ready.
    public func skip(by interval: TimeInterval) {
        seek(to: currentTime + interval)
    }

    /// Opens `file` in place of the current video: publishes it, then plays the published URL.
    /// Opening another video before this one is published supersedes it.
    public func open(_ file: URL) {
        video = Video(file: file)
        status = .publishing
        transport = nil
        itemObserver = nil
        seeker.reset()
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
            load(url)
            status = .ready
            transport = player.currentTransport
        case .failure(let error):
            status = .failed(error.localizedDescription)
        }
    }

    private func load(_ url: URL) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        itemObserver = PlayerItemObserver(player: player, item: item) { [weak self] change in
            self?.itemChanged(change)
        }
        player.play()
    }

    private func itemChanged(_ change: PlayerItemObserver.Change) {
        guard status == .ready else { return }
        switch change {
        case .failed(let message):
            status = .failed(message)
            transport = nil
        case .transport(let transport):
            self.transport = transport
        }
    }
}

/// Where a ``PlaybackModel``'s video stands.
public enum PlaybackStatus: Equatable, Sendable {
    /// No video has been opened.
    case idle
    /// The video is being published on the network.
    case publishing
    /// The player has the published URL; ``PlaybackModel/transport`` says whether it plays.
    case ready
    /// Publishing or playback failed with this description.
    case failed(String)
}
