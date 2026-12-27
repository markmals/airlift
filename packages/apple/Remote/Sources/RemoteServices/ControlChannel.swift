import Foundation
import Network
import RemoteDomain
import RemoteFeature
import Security
import Synchronization

/// The control channel's transport, shared by the Mac's server and the remote's connector: TCP,
/// TLS 1.2 with the remote key as the pre-shared key, and WebSocket frames that each carry one
/// JSON ``RemoteMessage``.
enum ControlChannel {
    /// The Bonjour service type; both apps list it in `NSBonjourServices`.
    static let serviceType = "_airlift-remote._tcp"
    /// How long either side waits for the handshake and the other side's hello.
    static let handshakeTimeout: Duration = .seconds(5)

    /// Names the key to TLS. Both sides hold the same single key, so the name is fixed.
    private static let keyIdentity = Data("airlift-remote".utf8)
    /// TLS_PSK_WITH_AES_128_GCM_SHA256 (RFC 5487). Security's `CipherSuite.h` constant is
    /// deprecated, so the value is spelled out.
    private static let cipherSuite: UInt16 = 0x00A8

    /// Where an advertised Mac's control server is.
    static func endpoint(of mac: AdvertisedMac) -> NWEndpoint {
        .service(name: mac.serviceName, type: serviceType, domain: "local.", interface: nil)
    }

    /// A Bonjour instance name for one launch: random, so it says nothing about the Mac and
    /// can't follow it from one network to the next.
    static func randomServiceName() -> String {
        let suffix = (0..<6).map { _ in String(Int.random(in: 0..<16), radix: 16) }.joined()
        return "Airlift \(suffix.uppercased())"
    }

    /// Parameters for both sides of a connection authenticated by `key`. Peer-to-peer Wi-Fi stays
    /// off: the devices share the TV's network, and peer-to-peer Wi-Fi slows it.
    static func parameters(key: RemoteKey) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let security = tls.securityProtocolOptions
        sec_protocol_options_add_pre_shared_key(
            security,
            dispatchData(key.bytes) as __DispatchData,
            dispatchData(keyIdentity) as __DispatchData
        )
        sec_protocol_options_append_tls_ciphersuite(
            security,
            tls_ciphersuite_t(rawValue: cipherSuite)!
        )
        sec_protocol_options_set_min_tls_protocol_version(security, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(security, .TLSv12)

        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10

        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.includePeerToPeer = false
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        // Over a pre-shared-key TLS session the HTTP upgrade request aborts the connection. Both
        // ends are Airlift, so the frames alone are enough.
        webSocket.skipHandshake = true
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        return parameters
    }

    private static func dispatchData(_ data: Data) -> DispatchData {
        data.withUnsafeBytes { DispatchData(bytes: $0) }
    }
}

/// How starting a connection ended.
enum OpenOutcome {
    case ready
    case failed(NWError)
    case timedOut
}

/// Lets exactly one of several racing callbacks act.
final class Once: Sendable {
    private let done = Atomic(false)

    /// True for the first caller only.
    func claim() -> Bool {
        !done.exchange(true, ordering: .acquiringAndReleasing)
    }
}

extension NWConnection {
    /// Starts the connection and returns once it is ready, failed, or `timeout` passed; a
    /// connection that times out is cancelled. A connection that would wait for a better network
    /// counts as failed.
    func open(on queue: DispatchQueue, timeout: Duration) async -> OpenOutcome {
        await withCheckedContinuation { continuation in
            let once = Once()
            stateUpdateHandler = { [weak self] state in
                let outcome: OpenOutcome
                switch state {
                case .ready: outcome = .ready
                case .waiting(let error), .failed(let error): outcome = .failed(error)
                case .cancelled: outcome = .timedOut
                default: return
                }
                guard once.claim() else { return }
                self?.stateUpdateHandler = nil
                continuation.resume(returning: outcome)
            }
            start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout.timeInterval) { [weak self] in
                guard once.claim() else { return }
                self?.stateUpdateHandler = nil
                self?.cancel()
                continuation.resume(returning: .timedOut)
            }
        }
    }

    /// Sends one message as a text frame. A failed send shows up as the connection ending.
    func send(_ message: RemoteMessage) {
        guard let frame = try? message.encoded() else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "message", metadata: [metadata])
        send(content: frame, contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// The next message, or nil once the connection ended or sent something that isn't one.
    func receiveMessage() async -> RemoteMessage? {
        await withCheckedContinuation { continuation in
            receiveMessage { content, _, _, error in
                guard error == nil, let content else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: try? RemoteMessage(decoding: content))
            }
        }
    }

    /// The next message within `timeout`; on timeout the connection is cancelled and the result
    /// is nil.
    func receiveMessage(on queue: DispatchQueue, timeout: Duration) async -> RemoteMessage? {
        let once = Once()
        queue.asyncAfter(deadline: .now() + timeout.timeInterval) { [weak self] in
            if once.claim() { self?.cancel() }
        }
        let message = await receiveMessage()
        _ = once.claim()
        return message
    }
}

extension Duration {
    /// The duration in seconds, for Dispatch.
    var timeInterval: TimeInterval {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
