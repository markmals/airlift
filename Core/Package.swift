// swift-tools-version: 6.2
import PackageDescription

// Airlift's media server: HTTP/1.1 request parsing, byte ranges, the catalog of published
// files, and the Network.framework listener that serves them. It imports no SwiftUI or
// AVFoundation, so it builds and tests headlessly with `swift test`.
let package = Package(
    name: "AirliftCore",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "AirliftCore", targets: ["AirliftCore"])
    ],
    targets: [
        .target(name: "AirliftCore"),
        .testTarget(name: "AirliftCoreTests", dependencies: ["AirliftCore"]),
    ],
    swiftLanguageModes: [.v6]
)
