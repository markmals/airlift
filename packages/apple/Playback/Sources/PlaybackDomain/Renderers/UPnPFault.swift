import Foundation

/// A renderer's refusal of a control request: the UPnP error in the SOAP fault it answers
/// with, under HTTP status 500.
public struct UPnPFault: Equatable, Sendable {
    /// The UPnP error code, such as 701 for a transition the renderer can't make now.
    public var code: Int?
    /// The renderer's own words for the error.
    public var message: String?

    /// Reads a SOAP envelope; nil when it holds no fault.
    public init?(_ envelope: Data) {
        guard let fault = XMLTree(parsing: envelope)?.first(named: "Fault") else { return nil }
        if let error = fault.first(named: "UPnPError") {
            code = error.text(of: "errorCode").flatMap { Int($0) }
            message = error.text(of: "errorDescription")
        } else {
            // A fault from the SOAP layer rather than the service has no UPnP error; its
            // `faultstring` is the only explanation.
            code = nil
            message = fault.text(of: "faultstring")
        }
    }
}
