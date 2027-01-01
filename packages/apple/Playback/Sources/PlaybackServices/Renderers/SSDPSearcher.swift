import Foundation
import PlaybackDomain
import Synchronization
import os

/// Searches for media renderers from one UDP socket and collects the answers that arrive
/// within a window.
struct SSDPSearcher: Sendable {
    /// UDP drops datagrams, so the search goes out this many times, a moment apart.
    private static let sends = 3
    private static let sendInterval = Duration.milliseconds(250)
    /// The longest one wait for an answer lasts, so a cancelled search stops promptly.
    private static let pollSlice = Duration.milliseconds(100)
    private static let log = Logger(subsystem: "me.malstrom.airlift", category: "renderers")

    /// Where the search goes: the SSDP multicast group, or a test's responder on loopback.
    let host: String
    let port: UInt16
    /// How long to listen for answers after the first search goes out.
    let window: Duration

    /// The description URLs the devices that answered gave, each once, in the order they
    /// answered.
    ///
    /// The socket's calls block, so the search runs on a dispatch thread rather than holding
    /// one of the cooperative pool's few threads for the whole window.
    func locations() async throws -> [URL] {
        let cancellation = CancellationFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try collect(until: cancellation) })
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    private func collect(until cancellation: CancellationFlag) throws -> [URL] {
        do {
            let socket = try UDPSocket()
            if let address = LANAddress.current() {
                try socket.sendMulticast(from: address)
            }
            return try search(on: socket, until: cancellation)
        } catch let error as POSIXError {
            throw RendererError(searchFailure: error)
        }
    }

    /// Sends the search on schedule and reads answers between sends until the window closes.
    private func search(
        on socket: borrowing UDPSocket,
        until cancellation: CancellationFlag
    ) throws -> [URL] {
        let start = ContinuousClock.now
        let deadline = start + window
        var sent = 0
        var locations: [URL] = []
        while ContinuousClock.now < deadline {
            if cancellation.isCancelled { throw CancellationError() }
            let nextSend = start + Self.sendInterval * sent
            if sent < Self.sends, ContinuousClock.now >= nextSend {
                try socket.send(SSDP.mediaRendererSearch, to: host, port: port)
                sent += 1
                continue
            }
            let wake = sent < Self.sends ? min(nextSend, deadline) : deadline
            let timeout = min(wake - ContinuousClock.now, Self.pollSlice)
            guard let datagram = try socket.receive(waitingUpTo: timeout),
                let answer = SSDPResponse(datagram), !locations.contains(answer.location)
            else { continue }
            Self.log.debug(
                "\(answer.uniqueServiceName ?? "-", privacy: .public) answered at \(answer.location, privacy: .public)"
            )
            locations.append(answer.location)
        }
        return locations
    }
}

/// Lets a task's cancellation reach the search loop, which runs outside any task.
private final class CancellationFlag: Sendable {
    private let cancelled = Atomic(false)

    var isCancelled: Bool {
        cancelled.load(ordering: .relaxed)
    }

    func cancel() {
        cancelled.store(true, ordering: .relaxed)
    }
}
