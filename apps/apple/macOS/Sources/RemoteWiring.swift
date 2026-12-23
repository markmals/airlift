import Foundation
import Observation
import PlaybackDomain
import PlaybackFeature
import RemoteDomain
import RemoteServices
import SystemConfiguration
import os

/// Connects the player window's model to the remote's control server: the server reads the
/// model's playback, and the model carries out remotes' commands. Neither feature imports the
/// other; this is the only place that knows both.
@MainActor
final class RemoteWiring {
    private static let log = Logger(subsystem: "me.malstrom.airlift", category: "remote")
    private static let installIDKey = "RemoteInstallID"

    private let model: PlaybackModel
    private let server: RemoteControlServer
    private var observation: Task<Void, Never>?

    init(model: PlaybackModel, server: RemoteControlServer) {
        self.model = model
        self.server = server
    }

    /// Starts the control server. Without a usable keychain, such as in a build signed to run
    /// locally, Airlift logs why and runs without the remote.
    func start() {
        let model = model
        let server = server
        Task {
            do {
                try await server.start(
                    playback: { Self.playback(of: model) },
                    perform: { Self.perform($0, on: model) }
                )
            } catch {
                Self.log.error("Airlift runs without the remote: \(error, privacy: .public)")
                return
            }
            observation = Self.observe(model) { server.playbackChanged() }
        }
    }

    /// What the remote hears the Mac is playing.
    static func playback(of model: PlaybackModel) -> RemotePlayback {
        let title = model.title ?? ""
        switch model.status {
        case .idle:
            return .nothingOpen
        case .publishing:
            return .preparing(title: title)
        case .ready:
            guard let transport = model.transport else { return .preparing(title: title) }
            return .ready(
                title: title,
                transport: RemoteTransport(
                    isPlaying: transport.isPlaying,
                    position: model.currentTime,
                    rate: transport.rate,
                    duration: transport.duration
                )
            )
        case .failed(let message):
            return .failed(title: model.title, message: message)
        }
    }

    /// Carries out a remote's command with the model's own operations.
    static func perform(_ command: RemoteCommand, on model: PlaybackModel) {
        switch command {
        case .play: model.play()
        case .pause: model.pause()
        case .seek(let time): model.seek(to: time)
        case .skip(let interval): model.skip(by: interval)
        }
    }

    /// Calls `changed` whenever what the remote hears about `model` changes, until the task is
    /// cancelled. The time isn't observed: it advances on its own, and remotes advance it too.
    static func observe(_ model: PlaybackModel, changed: @escaping @MainActor () -> Void)
        -> Task<Void, Never>
    {
        Task {
            let changes = Observations { @MainActor in
                PlaybackFacts(status: model.status, title: model.title, transport: model.transport)
            }
            for await _ in changes { changed() }
        }
    }

    /// This Mac as its remotes know it: an ID created once for this user, and the computer's
    /// name.
    static func identity(defaults: UserDefaults = .standard) -> MacIdentity {
        let installID: UUID
        if let stored = defaults.string(forKey: installIDKey).flatMap(UUID.init(uuidString:)) {
            installID = stored
        } else {
            installID = UUID()
            defaults.set(installID.uuidString, forKey: installIDKey)
        }
        let name = SCDynamicStoreCopyComputerName(nil, nil) as String? ?? "Mac"
        return MacIdentity(installID: installID, name: name)
    }
}

/// The facts the remote hears that change only when something happens, as opposed to the time.
private struct PlaybackFacts: Equatable, Sendable {
    let status: PlaybackStatus
    let title: String?
    let transport: Transport?
}
