import AppKit
import UniformTypeIdentifiers

/// The feature's root view: it accepts a video file dropped anywhere on it.
final class DropTargetView: NSView {
    private let open: @MainActor (URL) -> Void

    init(open: @escaping @MainActor (URL) -> Void) {
        self.open = open
        super.init(frame: NSRect(x: 0, y: 0, width: 896, height: 504))
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        Self.video(on: sender.draggingPasteboard) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let video = Self.video(on: sender.draggingPasteboard) else { return false }
        open(video)
        return true
    }

    /// The first movie file on `pasteboard`; other files and URLs are ignored.
    static func video(on pasteboard: NSPasteboard) -> URL? {
        let urls = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [
                .urlReadingFileURLsOnly: true,
                .urlReadingContentsConformToTypes: [UTType.movie.identifier],
            ]
        )
        return (urls as? [URL])?.first
    }
}
