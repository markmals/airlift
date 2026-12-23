import Foundation

/// A local video file the person opened.
public struct Video: Equatable, Sendable {
    public let file: URL

    public init(file: URL) {
        self.file = file
    }

    /// The file's name without its extension, as the window shows it.
    public var title: String {
        file.deletingPathExtension().lastPathComponent
    }
}
