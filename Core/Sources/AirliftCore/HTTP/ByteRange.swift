import Foundation

/// How a request's `Range` header applies to a file of a known size (RFC 9110 §14).
///
/// Players seek by asking for byte ranges, mostly open-ended ones such as `bytes=334849433-`.
public enum ByteRange: Equatable, Sendable {
    /// Send the whole file with 200: there is no header, or one this server ignores
    /// (another unit, a malformed range, or several ranges at once).
    case whole
    /// Send these bytes with 206.
    case partial(ClosedRange<Int64>)
    /// Answer 416: the range starts past the end of the file.
    case unsatisfiable

    public init(header: String?, fileSize: Int64) {
        guard let spec = header.flatMap(Self.singleRangeSpec) else {
            self = .whole
            return
        }
        let bounds = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard bounds.count == 2 else {
            self = .whole
            return
        }
        if bounds[0].isEmpty {
            self = Self.suffix(length: bounds[1], fileSize: fileSize)
        } else {
            self = Self.span(from: bounds[0], through: bounds[1], fileSize: fileSize)
        }
    }

    /// The `first-last` part of `bytes=first-last`, or nil when the header names another unit
    /// or more than one range.
    private static func singleRangeSpec(_ header: String) -> Substring? {
        let unit = "bytes="
        let trimmed = header.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix(unit) else { return nil }
        let spec = trimmed.dropFirst(unit.count)
        return spec.contains(",") ? nil : spec
    }

    /// `bytes=first-` or `bytes=first-last`.
    private static func span(from first: Substring, through last: Substring, fileSize: Int64)
        -> ByteRange
    {
        guard let start = Self.integer(first) else { return .whole }
        let requestedEnd: Int64
        if last.isEmpty {
            requestedEnd = fileSize - 1
        } else {
            guard let end = Self.integer(last), end >= start else { return .whole }
            requestedEnd = end
        }
        guard start < fileSize else { return .unsatisfiable }
        return .partial(start...min(requestedEnd, fileSize - 1))
    }

    /// `bytes=-length`: the last `length` bytes.
    private static func suffix(length: Substring, fileSize: Int64) -> ByteRange {
        guard let length = Self.integer(length) else { return .whole }
        guard length > 0, fileSize > 0 else { return .unsatisfiable }
        return .partial(max(0, fileSize - length)...(fileSize - 1))
    }

    /// Plain ASCII digits only: `Int64(_:)` alone would also accept a sign.
    private static func integer(_ digits: Substring) -> Int64? {
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int64(digits)
    }
}
