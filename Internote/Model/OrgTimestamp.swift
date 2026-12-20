import Foundation

/// Reads org timestamps such as `[2026-12-20 Sun 15:27]` or `<2026-12-20 Sun>`.
internal enum OrgTimestamp {
    /// The local date and time the timestamp names; nil when `text` doesn't start with one. The weekday is ignored, and a
    /// timestamp without a time means midnight.
    internal static func date(from text: String, calendar: Calendar = .current) -> Date? {
        let pattern = /^[\[<](\d{4})-(\d{2})-(\d{2})(?:\s+[^\s\d\]>][^\s\]>]*)?(?:\s+(\d{1,2}):(\d{2}))?[\]>]/
        guard let match = text.trimmingCharacters(in: .whitespaces).firstMatch(of: pattern) else {
            return nil
        }
        var components = DateComponents()
        components.year = Int(match.1)
        components.month = Int(match.2)
        components.day = Int(match.3)
        components.hour = match.4.flatMap { Int($0) } ?? 0
        components.minute = match.5.flatMap { Int($0) } ?? 0
        return calendar.date(from: components)
    }
}
