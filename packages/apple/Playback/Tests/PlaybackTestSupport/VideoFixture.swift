import AVFoundation
import CoreVideo

/// A real video the player can load, so suites can play, pause and seek with a known duration
/// without a binary in the repository.
///
/// The file is silent, so nothing depends on an audio device, and small: 160 × 96 H.264 at two
/// frames per second with a key frame every second. It is written into the temporary directory
/// on first use and shared by the rest of the test process.
public enum VideoFixture {
    /// The video's length in seconds.
    public static let duration: TimeInterval = 30

    private static let framesPerSecond = 2
    private static let width = 160
    private static let height = 96
    private static let written = Task { try await write() }

    /// The video's file, written on the first call.
    public static func file() async throws -> URL {
        try await written.value
    }

    private static func write() async throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "Airlift-\(UUID().uuidString).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [AVVideoMaxKeyFrameIntervalKey: framesPerSecond],
            ]
        )
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
        try writer.start()
        writer.startSession(atSourceTime: .zero)

        let frames = Int(duration) * framesPerSecond
        let timescale = CMTimeScale(framesPerSecond)
        for frame in 0..<frames {
            let shade = UInt8(frame * 255 / frames)
            let time = CMTime(value: CMTimeValue(frame), timescale: timescale)
            try await receiver.append(try pixelBuffer(shade: shade), with: time)
        }
        receiver.finish()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: timescale))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? WriteFailed() }
        return url
    }

    /// A frame filled with one shade of gray, so consecutive frames differ.
    private static func pixelBuffer(shade: UInt8) throws -> CVReadOnlyPixelBuffer {
        var buffer = try CVMutablePixelBuffer(
            CVPixelBufferCreationAttributes(
                pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA),
                size: CVImageSize(width: width, height: height)
            )
        )
        buffer.accessUnsafeMutableRawPlaneBytes { planes in
            for plane in planes {
                plane.bytes.initializeMemory(as: UInt8.self, repeating: shade)
            }
        }
        return CVReadOnlyPixelBuffer(buffer)
    }

    private struct WriteFailed: Error {}
}
