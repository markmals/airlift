import Foundation
import PlaybackDomain

/// Why a search for renderers, or a request to one, failed.
public enum RendererError: LocalizedError, Equatable {
    /// macOS denied Airlift Local Network access, so the search couldn't go out.
    case localNetworkDenied
    /// The search couldn't go out for another reason, such as the Mac having no network.
    case searchFailed(String)
    /// The renderer couldn't be reached, as when it is off or has left the network.
    case unreachable(renderer: String)
    /// The renderer didn't answer within the time Airlift gives it.
    case timedOut(renderer: String)
    /// The renderer answered with an error, in its own words and UPnP code when it gave them.
    case refused(renderer: String, code: Int?, reason: String?)
    /// The renderer's answer wasn't the response Airlift asked for.
    case unreadableResponse(renderer: String)

    public var errorDescription: String? {
        switch self {
        case .localNetworkDenied:
            "Airlift needs Local Network access to find TVs. Allow it in System Settings > "
                + "Privacy & Security > Local Network."
        case .searchFailed(let reason):
            "Airlift couldn't search the network for TVs: \(reason)"
        case .unreachable(let renderer):
            "Airlift couldn't reach \(renderer). Check that it's on and on the same network as "
                + "this Mac."
        case .timedOut(let renderer):
            "\(renderer) didn't answer in time."
        case .refused(let renderer, let code, let reason):
            "\(renderer) refused the request"
                + (reason.map { ": \($0)" } ?? "")
                + (code.map { " (UPnP error \($0))" } ?? "") + "."
        case .unreadableResponse(let renderer):
            "\(renderer) sent an answer Airlift couldn't read."
        }
    }
}

extension RendererError {
    /// A search socket's failure. Sending to the multicast group fails with `EHOSTUNREACH` when
    /// macOS denies Local Network access, rather than with a permission error.
    init(searchFailure: POSIXError) {
        if searchFailure.code == .EHOSTUNREACH {
            self = .localNetworkDenied
        } else {
            self = .searchFailed(String(cString: strerror(searchFailure.code.rawValue)))
        }
    }

    /// A renderer's answer with an error `status`, in its own words when the body is a SOAP
    /// fault.
    init(refusal body: Data, status: Int, renderer: String) {
        if let fault = UPnPFault(body) {
            self = .refused(renderer: renderer, code: fault.code, reason: fault.message)
        } else {
            self = .refused(renderer: renderer, code: nil, reason: "HTTP status \(status)")
        }
    }

    /// A control request's failure on its way to or from `renderer`.
    init(_ failure: URLError, renderer: String) {
        self =
            failure.code == .timedOut
            ? .timedOut(renderer: renderer) : .unreachable(renderer: renderer)
    }
}
