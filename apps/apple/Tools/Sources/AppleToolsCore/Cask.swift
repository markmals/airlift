/// The Homebrew cask that installs the notarized macOS release from its GitHub release.
public struct Cask: Equatable, Sendable {
    public var token = "airlift"
    public var name = "Airlift"
    public var description = "Play local videos on AirPlay TVs that refuse files from a Mac"
    public var repository = "markmals/airlift"
    public var app = "Airlift.app"
    public var asset = "Airlift.zip"
    public let version: String
    public let sha256: String

    public init(version: String, sha256: String) {
        self.version = version
        self.sha256 = sha256
    }

    /// `Casks/<token>.rb`, for the tap repository.
    public var path: String { "Casks/\(token).rb" }

    /// The cask's Ruby source. Knope tags releases `v<version>`.
    public func render() -> String {
        """
        cask "\(token)" do
          version "\(version)"
          sha256 "\(sha256)"

          url "https://github.com/\(repository)/releases/download/v#{version}/\(asset)"
          name "\(name)"
          desc "\(description)"
          homepage "https://github.com/\(repository)"

          app "\(app)"
        end

        """
    }
}
