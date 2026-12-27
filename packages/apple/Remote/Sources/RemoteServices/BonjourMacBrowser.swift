import Foundation
import Network
import RemoteFeature

/// Finds Airlift advertised over Bonjour on the local network.
public struct BonjourMacBrowser: MacBrowser {
    /// `kDNSServiceErr_PolicyDenied`: the person hasn't allowed local network access.
    private static let policyDenied: DNSServiceErrorType = -65_570

    public init() {}

    public func browse() -> AsyncStream<BrowseEvent> {
        AsyncStream { continuation in
            let parameters = NWParameters()
            parameters.includePeerToPeer = false
            let browser = NWBrowser(
                for: .bonjour(type: ControlChannel.serviceType, domain: nil),
                using: parameters
            )
            browser.browseResultsChangedHandler = { results, _ in
                continuation.yield(.found(Self.advertised(in: results)))
            }
            browser.stateUpdateHandler = { [weak browser] state in
                switch state {
                case .ready:
                    continuation.yield(.found(Self.advertised(in: browser?.browseResults ?? [])))
                case .waiting(let error), .failed(let error):
                    if case .dns(Self.policyDenied) = error {
                        continuation.yield(.localNetworkDenied)
                    }
                default:
                    break
                }
            }
            continuation.onTermination = { _ in browser.cancel() }
            browser.start(queue: DispatchQueue(label: "me.malstrom.airlift.remote.browser"))
        }
    }

    private static func advertised(in results: Set<NWBrowser.Result>) -> Set<AdvertisedMac> {
        Set(
            results.compactMap { result in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                return AdvertisedMac(serviceName: name)
            }
        )
    }
}
