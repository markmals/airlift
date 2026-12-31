import Foundation
import PlaybackDomain
import PlaybackFeature
import Synchronization

/// Renderers a test controls. A search finds the renderers the test lists; every command is
/// recorded and moves the reported state the way a TV does: loading leaves the media stopped at
/// the start, play and pause change what it is doing, and a seek moves its time. Time doesn't pass
/// on its own; a test moves it, or changes anything else, with ``update(_:)``, as the TV's own
/// remote would.
public final class FakeRenderers: MediaRenderers {
    /// A command a renderer received, naming the renderer by its ID.
    public enum Command: Equatable, Sendable {
        case load(URL, title: String, on: String)
        case play(on: String)
        case pause(on: String)
        case seek(TimeInterval, on: String)
        case stop(on: String)
    }

    /// The kinds of command a test can make a renderer refuse.
    public enum Kind: Sendable {
        case load, play, pause, seek, stop
    }

    public static let livingRoom = MediaRenderer(
        id: "uuid:living-room",
        name: "Living Room TV",
        controlURL: URL(string: "http://192.0.2.2:1842/AVTransport/control.xml")!
    )
    public static let bedroom = MediaRenderer(
        id: "uuid:bedroom",
        name: "Bedroom TV",
        controlURL: URL(string: "http://192.0.2.3:1842/AVTransport/control.xml")!
    )

    /// The length every loaded video reports, in seconds.
    public static let duration: TimeInterval = 600

    private struct State {
        var found: [MediaRenderer]
        var searchFailure: (any Error)?
        var searches = 0
        var commands: [Command] = []
        var refusals: [Kind: any Error] = [:]
        var refusesSeekingWhilePaused = false
        var delays: [Kind: Duration] = [:]
        var isUnreachable = false
        var reported = RendererState(activity: .noMedia, media: nil, position: nil, duration: nil)
    }

    private let state: Mutex<State>

    public init(found: [MediaRenderer] = [FakeRenderers.livingRoom, FakeRenderers.bedroom]) {
        state = Mutex(State(found: found))
    }

    /// How many searches have run.
    public var searches: Int { state.withLock { $0.searches } }
    /// The commands received, in order.
    public var commands: [Command] { state.withLock { $0.commands } }
    /// What the renderer reports now.
    public var reported: RendererState { state.withLock { $0.reported } }

    /// Changes what the renderer reports, as its own remote or the end of the video would.
    public func update(_ change: (inout RendererState) -> Void) {
        state.withLock { change(&$0.reported) }
    }

    /// Makes searches fail with `error`, or succeed again with nil.
    public func failSearches(with error: (any Error)?) {
        state.withLock { $0.searchFailure = error }
    }

    /// Makes every later command of `kind` fail with `error`.
    public func refuse(_ kind: Kind, with error: any Error) {
        state.withLock { $0.refusals[kind] = error }
    }

    /// Makes every later command of `kind` take `delay` to reach the renderer, as a slow TV's
    /// would.
    public func delay(_ kind: Kind, by delay: Duration) {
        state.withLock { $0.delays[kind] = delay }
    }

    /// Makes every seek fail while the renderer is paused, as LG TVs' do.
    public func refuseSeekingWhilePaused() {
        state.withLock { $0.refusesSeekingWhilePaused = true }
    }

    /// Makes every query and command fail, as when the TV is switched off at the wall.
    public func becomeUnreachable() {
        state.withLock { $0.isUnreachable = true }
    }

    public func search() async throws -> [MediaRenderer] {
        try state.withLock {
            $0.searches += 1
            if let failure = $0.searchFailure { throw failure }
            return $0.found
        }
    }

    public func load(_ media: URL, title: String, on renderer: MediaRenderer) async throws {
        try await receive(.load(media, title: title, on: renderer.id), kind: .load) {
            $0 = RendererState(
                activity: .stopped,
                media: media,
                position: 0,
                duration: Self.duration
            )
        }
    }

    public func play(on renderer: MediaRenderer) async throws {
        try await receive(.play(on: renderer.id), kind: .play) { $0.activity = .playing }
    }

    public func pause(on renderer: MediaRenderer) async throws {
        try await receive(.pause(on: renderer.id), kind: .pause) { $0.activity = .paused }
    }

    public func seek(to time: TimeInterval, on renderer: MediaRenderer) async throws {
        try await receive(.seek(time, on: renderer.id), kind: .seek) { $0.position = time }
    }

    public func stop(on renderer: MediaRenderer) async throws {
        try await receive(.stop(on: renderer.id), kind: .stop) { $0.activity = .stopped }
    }

    public func state(of renderer: MediaRenderer) async throws -> RendererState {
        try state.withLock {
            if $0.isUnreachable { throw RendererUnavailable() }
            return $0.reported
        }
    }

    private func receive(
        _ command: Command,
        kind: Kind,
        effect: (inout RendererState) -> Void
    ) async throws {
        if let delay = state.withLock({ $0.delays[kind] }) { try await Task.sleep(for: delay) }
        try state.withLock {
            if $0.isUnreachable { throw RendererUnavailable() }
            $0.commands.append(command)
            if let refusal = $0.refusals[kind] { throw refusal }
            if kind == .seek, $0.refusesSeekingWhilePaused, $0.reported.activity == .paused {
                throw RendererUnavailable()
            }
            effect(&$0.reported)
        }
    }
}

/// A renderer failure with a readable description.
public struct RendererUnavailable: LocalizedError {
    public init() {}

    public var errorDescription: String? { "The TV didn’t answer." }
}
