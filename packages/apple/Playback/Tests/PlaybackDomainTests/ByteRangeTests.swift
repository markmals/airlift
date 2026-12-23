import Testing

@testable import PlaybackDomain

@Suite("Byte ranges")
struct ByteRangeTests {
    @Test(
        "Ranges inside the file are served as partial content",
        arguments: [
            ("bytes=0-99", 0...99),
            ("bytes=900-", 900...999),
            ("bytes=-100", 900...999),
            ("bytes=500-5000", 500...999),
            ("bytes=-5000", 0...999),
            ("Bytes=10-19", 10...19),
        ] as [(String, ClosedRange<Int64>)]
    )
    func partial(header: String, expected: ClosedRange<Int64>) {
        #expect(ByteRange(header: header, fileSize: 1000) == .partial(expected))
    }

    @Test(
        "Ranges that start past the end are unsatisfiable",
        arguments: ["bytes=1000-", "bytes=1000-1200", "bytes=-0"]
    )
    func unsatisfiable(header: String) {
        #expect(ByteRange(header: header, fileSize: 1000) == .unsatisfiable)
    }

    @Test(
        "Headers this server ignores send the whole file",
        arguments: [nil, "items=0-9", "bytes=0-1,5-9", "bytes=9-5", "bytes=+5-9", "bytes=abc"]
            as [String?]
    )
    func whole(header: String?) {
        #expect(ByteRange(header: header, fileSize: 1000) == .whole)
    }

    @Test("Any range of an empty file is unsatisfiable")
    func emptyFile() {
        #expect(ByteRange(header: "bytes=0-", fileSize: 0) == .unsatisfiable)
        #expect(ByteRange(header: "bytes=-10", fileSize: 0) == .unsatisfiable)
    }
}
