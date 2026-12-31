import Foundation
import Testing

@testable import PlaybackServices

@Suite("Renderer errors")
struct RendererErrorTests {
    @Test("A search the Local Network permission blocks tells the person where to allow it")
    func localNetworkDenied() {
        let error = RendererError(searchFailure: POSIXError(.EHOSTUNREACH))
        #expect(error == .localNetworkDenied)
        #expect(
            error.localizedDescription.contains(
                "System Settings > Privacy & Security > Local Network"
            )
        )
    }

    @Test("Another search failure gives the system's reason")
    func searchFailed() {
        let error = RendererError(searchFailure: POSIXError(.ENETUNREACH))
        #expect(error == .searchFailed("Network is unreachable"))
    }

    @Test("An error status without a SOAP fault reports the status")
    func httpStatus() {
        let error = RendererError(refusal: Data("Not Found".utf8), status: 404, renderer: "Den TV")
        #expect(error.localizedDescription == "Den TV refused the request: HTTP status 404.")
    }
}
