import AVFoundation
import LatestTask
import Observation
import PlaybackDomain

/// The state of Airlift's player window: which video is open, where it plays, and whether it
/// plays.
///
/// The model never plays a file directly. It publishes the file through a ``MediaPublisher``
/// and plays the published URL, so when the person picks an AirPlay receiver, AVFoundation hands
/// the receiver a URL it can fetch rather than media stored on this Mac, which receivers such as
/// Samsung TVs refuse. A DLNA renderer is handed the same URL directly (see
/// ``play(on:)``).
@MainActor
@Observable
public final class PlaybackModel {
    /// The player the window's player view shows; AirPlay routes it.
    public let player: AVPlayer
    /// The open video, or nil before the first one.
    public private(set) var video: Video?
    public internal(set) var status: PlaybackStatus = .idle
    /// How playback moves through the open video, on this Mac's player or the renderer it was
    /// handed to; nil unless ``status`` is ``PlaybackStatus/ready``, and while a renderer is
    /// still starting the video. It changes only when playback changes course (a play, pause,
    /// rate change, jump in time, or the duration becoming known, including through the player
    /// view's own controls, an AirPlay receiver or a renderer's own remote), never as time passes.
    public internal(set) var transport: Transport?
    /// Where the open video plays.
    public internal(set) var destination: PlaybackDestination = .mac
    /// The DLNA renderers the latest search found, sorted by name, plus the one playing the
    /// video if that search missed it.
    public internal(set) var renderers: [MediaRenderer] = []
    public internal(set) var isSearchingForRenderers = false
    /// Why the latest search for renderers failed; nil once one succeeds.
    public internal(set) var rendererSearchFailure: String?
    /// What went wrong on a renderer; cleared by the next command, open or change of destination.
    var rendererFailure: String?

    @ObservationIgnored private let publisher: any MediaPublisher
    @ObservationIgnored let mediaRenderers: any MediaRenderers
    @ObservationIgnored let rendererPollInterval: Duration
    @ObservationIgnored private let latestPublish = LatestTask<URL>()
    @ObservationIgnored let latestSearch = LatestTask<[MediaRenderer]>()
    @ObservationIgnored var publishedURL: URL?
    @ObservationIgnored var session: RendererSession?
    /// The last stop sent to a renderer the video left, which the next session on that renderer
    /// waits for.
    @ObservationIgnored var pendingStop: (renderer: MediaRenderer, task: Task<Void, Never>)?
    @ObservationIgnored private var itemObserver: PlayerItemObserver?
    @ObservationIgnored let seeker: PlayerSeeker

    /// - Parameter pollInterval: How often a renderer playing the video is asked what it is
    ///   doing.
    public init(
        publisher: any MediaPublisher,
        renderers: any MediaRenderers,
        pollingRenderersEvery pollInterval: Duration = .seconds(1)
    ) {
        let player = AVPlayer()
        self.player = player
        self.publisher = publisher
        mediaRenderers = renderers
        rendererPollInterval = pollInterval
        seeker = PlayerSeeker(player: player)
    }

    /// The open video's name, for the window title.
    public var title: String? { video?.title }

    /// What went wrong, for a banner; nil unless the last open, playback or renderer failed.
    public var failureMessage: String? {
        if case .failed(let message) = status { message } else { rendererFailure }
    }

    /// The time in the open video now, in seconds, on this Mac's player or the renderer playing
    /// it, counting a seek in progress as landed; 0 with nothing loaded. Reading it isn't
    /// observed: it changes continuously, so read it when needed.
    public var currentTime: TimeInterval { session?.currentTime ?? seeker.currentTime }

    // `transport` is set exactly while the video is ready to play where it's headed, so the
    // operations check it alone. A session exists exactly while a renderer plays the video.

    /// Plays the open video. Does nothing unless the video is ready.
    public func play() {
        guard transport != nil else { return }
        if let session {
            rendererFailure = nil
            session.play()
        } else {
            player.play()
        }
    }

    /// Pauses the open video. Does nothing unless the video is ready.
    public func pause() {
        guard transport != nil else { return }
        if let session {
            rendererFailure = nil
            session.pause()
        } else {
            player.pause()
        }
    }

    /// Moves to `time`, in seconds, clamped to the start and, when known, the duration. The
    /// latest seek wins: a newer one abandons a seek still in progress. Does nothing unless the
    /// video is ready.
    public func seek(to time: TimeInterval) {
        guard let transport else { return }
        if let session {
            rendererFailure = nil
            session.seek(to: transport.clamped(time))
        } else {
            seeker.seek(to: transport.clamped(time))
        }
    }

    /// Moves by `interval` seconds, back when negative, from ``currentTime``, so quick skips add
    /// up, then clamps like ``seek(to:)``. Does nothing unless the video is ready.
    public func skip(by interval: TimeInterval) {
        seek(to: currentTime + interval)
    }

    /// Opens `file` in place of the current video: publishes it, then plays the published URL
    /// where the current video played. Opening another video before this one is published
    /// supersedes it.
    public func open(_ file: URL) {
        video = Video(file: file)
        status = .publishing
        transport = nil
        rendererFailure = nil
        endSession(stoppingRenderer: true)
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
            status = .ready
            guard case .renderer(let renderer) = destination else {
                load(url, playing: true)
                transport = player.currentTransport
                return
            }
            load(url, playing: false)
            startSession(on: renderer, at: 0, playing: true)
        case .failure(let error):
            status = .failed(error.localizedDescription)
        }
    }

    private func load(_ url: URL, playing: Bool) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        itemObserver = PlayerItemObserver(player: player, item: item) { [weak self] change in
            self?.itemChanged(change)
        }
        if playing { player.play() }
    }

    private func itemChanged(_ change: PlayerItemObserver.Change) {
        // While a renderer plays the video, the Mac's paused player has nothing to say.
        guard status == .ready, destination == .mac else { return }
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
    /// The video is published; ``PlaybackModel/transport`` says whether it plays.
    case ready
    /// Publishing or playback failed with this description.
    case failed(String)
}
