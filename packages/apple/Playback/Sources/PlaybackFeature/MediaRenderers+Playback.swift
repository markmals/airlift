import Foundation
import PlaybackDomain

/// Sequences of commands that a renderer only accepts in a certain order or state.
extension MediaRenderers {
    /// Plays the media `renderer` was just handed, waits for it to start, then moves it to
    /// `position` and pauses it unless `playing`. A renderer only seeks media it plays.
    func start(
        at position: TimeInterval,
        playing: Bool,
        on renderer: MediaRenderer,
        pollInterval: Duration
    ) async throws {
        try await play(on: renderer)
        try await waitUntilPlaying(renderer, pollInterval: pollInterval)
        if position >= 1 { try await seek(to: position, on: renderer) }
        if !playing { try await pause(on: renderer) }
    }

    /// Moves `renderer` to `time`. One that refuses because it is paused, as LG TVs do (UPnP
    /// error 501), plays for a moment around the seek and is paused again, whether the seek
    /// then lands or not.
    func seekEvenIfPaused(
        to time: TimeInterval,
        on renderer: MediaRenderer,
        pollInterval: Duration
    ) async throws {
        do {
            try await seek(to: time, on: renderer)
        } catch {
            guard try await state(of: renderer).activity == .paused else { throw error }
            try await play(on: renderer)
            do {
                try await waitUntilPlaying(renderer, pollInterval: pollInterval)
                try await seek(to: time, on: renderer)
            } catch {
                // The person left it paused; the failed seek is what they need to hear about.
                _ = try? await pause(on: renderer)
                throw error
            }
            try await pause(on: renderer)
        }
    }

    private func waitUntilPlaying(_ renderer: MediaRenderer, pollInterval: Duration)
        async throws
    {
        let deadline = ContinuousClock.now + .seconds(20)
        while try await state(of: renderer).activity != .playing {
            guard ContinuousClock.now < deadline else { throw NotStarted(renderer: renderer) }
            try await Task.sleep(for: pollInterval)
        }
    }
}

/// A renderer that took the media but never played it.
private struct NotStarted: LocalizedError {
    let renderer: MediaRenderer

    var errorDescription: String? {
        "\(renderer.name) didn’t start playing the video. It may not support the video’s format."
    }
}
