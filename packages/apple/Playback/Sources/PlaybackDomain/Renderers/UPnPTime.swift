import Foundation

/// AVTransport's clock times: `H+:MM:SS`, optionally with a decimal fraction of a second.
enum UPnPTime {
    /// `seconds` to the nearest whole second, such as `0:20:00`, the form LG TVs accept as a
    /// Seek target.
    static func string(from seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded())
        return String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }

    /// The seconds a time stands for; nil for `NOT_IMPLEMENTED`, an empty value, or anything
    /// else that isn't a time.
    static func seconds(from text: String) -> TimeInterval? {
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count == 3 else { return nil }
        let secondsField = fields[2].split(
            separator: ".",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard isDigits(fields[0]), fields[1].count == 2, isDigits(fields[1]),
            secondsField[0].count == 2, secondsField.allSatisfy(isDigits),
            let hours = Double(fields[0]), let minutes = Double(fields[1]),
            let seconds = Double(fields[2]), minutes < 60, seconds < 60
        else { return nil }
        return hours * 3600 + minutes * 60 + seconds
    }

    private static func isDigits(_ field: Substring) -> Bool {
        !field.isEmpty && field.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
