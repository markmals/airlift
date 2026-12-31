import Foundation
import PlaybackDomain
import os

/// Plays the open video on one DLNA renderer: hands the renderer the published URL, mirrors what
/// it reports as a ``Transport``, and sends it the model's transport operations one at a time.
///
/// A renderer only answers questions, so the session asks what it is doing every poll interval
/// and after every command. Like the Mac's own player, it reports a transport only when playback
/// changes course; between reports, ``currentTime`` extrapolates from the latest answer. Once the
/// session ends, it reports nothing more.
@MainActor
final class RendererSession {
    /// What the session reports.
    enum Change {
        /// Playback on the renderer started or changed course; this is the transport now.
        case transport(Transport)
        /// The renderer refused a command, for this reason. Playback stays on the renderer.
        case refused(String)
        /// The renderer let go of the video, as when the person leaves its player or plays
        /// something else on it.
        case ended
        /// The renderer couldn't start the video or stopped answering, for this reason.
        case failed(String)
    }

    /// How far, in seconds, a reported time may stray from the extrapolated one before it counts
    /// as a jump. Renderers report whole seconds, a poll interval late.
    private static let jumpTolerance: TimeInterval = 2
    /// How many polls in a row may fail before the renderer counts as gone.
    private static let failedPollLimit = 3
    private static let log = Logger(subsystem: "me.malstrom.airlift", category: "renderer")

    let renderer: MediaRenderer
    private let media: URL
    private let renderers: any MediaRenderers
    private let pollInterval: Duration
    private let report: (Change) -> Void
    /// Whether the video plays once the renderer has started it, as the person left it.
    private let startsPlaying: Bool
    private var running: Task<Void, Never>?
    private var commands: Task<Void, Never>?
    private var hasEnded = false
    /// Stopping the renderer after the session ended, which a later session on the same renderer
    /// waits for, so this stop can't land on its video.
    private(set) var stopping: Task<Void, Never>?

    /// The renderer's latest answer, which ``currentTime`` extrapolates from.
    private var sample: Sample
    /// The transport last reported, and when.
    private var reported: (transport: Transport, at: ContinuousClock.Instant)?
    private var polls = 0
    private var appliedPoll = 0
    private var failedPolls = 0
    /// Where the latest seek is headed, until a poll that began after it ended is applied.
    private var seekTarget: TimeInterval?
    private var issuedSeeks = 0
    private var finishedSeeks = 0

    private struct Sample {
        var position: TimeInterval
        var rate: Double
        var duration: TimeInterval?
        var at: ContinuousClock.Instant
    }

    /// Hands `media`, titled `title`, to `renderer` once `previousStop` is done, and moves it to
    /// `position`, playing or paused as the video was, then polls it every `pollInterval` until
    /// the session ends.
    init(
        renderer: MediaRenderer,
        media: URL,
        title: String,
        at position: TimeInterval,
        playing: Bool,
        after previousStop: Task<Void, Never>?,
        renderers: any MediaRenderers,
        pollInterval: Duration,
        report: @escaping (Change) -> Void
    ) {
        self.renderer = renderer
        self.media = media
        self.renderers = renderers
        self.pollInterval = pollInterval
        self.report = report
        startsPlaying = playing
        sample = Sample(position: position, rate: 0, duration: nil, at: .now)
        running = Task { [weak self] in
            await previousStop?.value
            do {
                try await renderers.load(media, title: title, on: renderer)
            } catch {
                // Nothing of Airlift's is on the renderer yet, so whatever it plays stays.
                self?.fail(error.localizedDescription, stoppingRenderer: false)
                return
            }
            do {
                try await renderers.start(
                    at: position,
                    playing: playing,
                    on: renderer,
                    pollInterval: pollInterval
                )
            } catch {
                self?.fail(error.localizedDescription, stoppingRenderer: true)
                return
            }
            while !Task.isCancelled {
                await self?.poll()
                do { try await Task.sleep(for: pollInterval) } catch { return }
            }
        }
    }

    isolated deinit {
        running?.cancel()
        commands?.cancel()
    }

    /// Whether the video plays on the renderer, or will once the renderer has started it.
    var isPlaying: Bool { reported?.transport.isPlaying ?? startsPlaying }

    /// Where a seek in progress is headed, or else the renderer's time now, extrapolated from its
    /// latest answer, in seconds.
    var currentTime: TimeInterval {
        if let seekTarget { return seekTarget }
        let elapsed = sample.rate * (ContinuousClock.now - sample.at).seconds
        let time = sample.position + elapsed
        return sample.duration.map { min(time, $0) } ?? time
    }

    func play() {
        send { try await $0.play(on: $1) }
    }

    func pause() {
        send { try await $0.pause(on: $1) }
    }

    /// Moves the renderer to `time`, in seconds. Until a later answer says where the renderer
    /// is, ``currentTime`` is `time`, so quick skips add up.
    func seek(to time: TimeInterval) {
        issuedSeeks += 1
        let seek = issuedSeeks
        seekTarget = time
        let pollInterval = pollInterval
        send(
            { try await $0.seekEvenIfPaused(to: time, on: $1, pollInterval: pollInterval) },
            finished: { [weak self] in
                guard let self else { return }
                finishedSeeks = max(finishedSeeks, seek)
            }
        )
    }

    /// Stops polling and reporting. With `stoppingRenderer`, the renderer is told to stop once
    /// any command already sent has gone through.
    func end(stoppingRenderer: Bool) {
        guard !hasEnded else { return }
        hasEnded = true
        running?.cancel()
        commands?.cancel()
        guard stoppingRenderer else { return }
        let previous = commands
        stopping = Task { [renderers, renderer] in
            await previous?.value
            do {
                try await renderers.stop(on: renderer)
            } catch {
                // The renderer may already be off or playing something else; nothing waits on it.
                Self.log.notice(
                    "Couldn't stop \(renderer.name, privacy: .public): \(error, privacy: .public)"
                )
            }
        }
    }

    /// Sends `command` after the commands before it, then polls so the transport catches up.
    private func send(
        _ command: @escaping @Sendable (any MediaRenderers, MediaRenderer) async throws -> Void,
        finished: (@MainActor () -> Void)? = nil
    ) {
        guard !hasEnded else { return }
        let previous = commands
        commands = Task { [weak self, renderers, renderer] in
            await previous?.value
            guard !Task.isCancelled else { return }
            do {
                try await command(renderers, renderer)
            } catch {
                self?.refuse(error.localizedDescription)
            }
            finished?()
            await self?.poll()
        }
    }

    private func poll() async {
        polls += 1
        let poll = polls
        let seeksEnded = finishedSeeks
        do {
            let state = try await renderers.state(of: renderer)
            apply(state, poll: poll, seeksEnded: seeksEnded)
        } catch {
            guard !hasEnded, poll > appliedPoll else { return }
            failedPolls += 1
            guard failedPolls >= Self.failedPollLimit else { return }
            fail(
                "Airlift lost touch with \(renderer.name): \(error.localizedDescription)",
                stoppingRenderer: true
            )
        }
    }

    /// Mirrors an answer, unless a poll that began later was already applied.
    private func apply(_ state: RendererState, poll: Int, seeksEnded: Int) {
        guard !hasEnded, poll > appliedPoll else { return }
        appliedPoll = poll
        failedPolls = 0
        if state.activity == .noMedia || state.media.map({ !Self.isSame($0, as: media) }) == true {
            end(stoppingRenderer: false)
            report(.ended)
            return
        }
        if seeksEnded == issuedSeeks { seekTarget = nil }
        let now = ContinuousClock.now
        sample = Sample(
            position: state.position ?? currentTime,
            rate: state.activity == .playing ? 1 : 0,
            duration: state.duration ?? sample.duration,
            at: now
        )
        let transport = Transport(
            isPlaying: state.activity == .playing || state.activity == .transitioning,
            position: sample.position,
            rate: sample.rate,
            duration: sample.duration
        )
        guard changesCourse(transport, at: now) else { return }
        reported = (transport, now)
        report(.transport(transport))
    }

    private func changesCourse(_ transport: Transport, at now: ContinuousClock.Instant) -> Bool {
        guard let reported else { return true }
        let (last, at) = reported
        guard transport.isPlaying == last.isPlaying, transport.rate == last.rate,
            transport.duration == last.duration
        else { return true }
        let expected = last.position + last.rate * (now - at).seconds
        return abs(transport.position - expected) > Self.jumpTolerance
    }

    private func refuse(_ message: String) {
        guard !hasEnded else { return }
        report(.refused(message))
    }

    private func fail(_ message: String, stoppingRenderer: Bool) {
        guard !hasEnded else { return }
        end(stoppingRenderer: stoppingRenderer)
        report(.failed(message))
    }

    /// Whether the media a renderer reports is the video it was handed. Renderers may echo the
    /// URL with its path encoded differently.
    private static func isSame(_ reported: URL, as media: URL) -> Bool {
        reported.host() == media.host() && reported.port == media.port
            && reported.path(percentEncoded: false) == media.path(percentEncoded: false)
    }

}

extension Duration {
    fileprivate var seconds: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
