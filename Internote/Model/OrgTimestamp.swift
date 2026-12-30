import Foundation

/// Reads org timestamps such as `[2026-12-20 Sun 15:27]` or `<2026-12-20 Sun>`.
internal enum OrgTimestamp {
    /// The calendar of dates in files and their names, whatever the user has chosen for the Mac: other apps and other Macs read them too, and in a
    /// Buddhist calendar this year is 2569.
    internal static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// The local date and time the timestamp names; nil when `text` doesn't start with one, or no calendar has that day or that time. The weekday is
    /// ignored, and a timestamp without a time means midnight.
    internal static func date(from text: String, timeZone: TimeZone = .current) -> Date? {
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
        // A calendar makes March 3 of February 31. In a time zone without daylight saving time, only what doesn't exist changes: the hour that is
        // skipped here in spring may well be when the note was made somewhere else.
        guard components.isValidDate(in: Self.calendar(in: .gmt)) == true else {
            return nil
        }
        return Self.calendar(in: timeZone).date(from: components)
    }
}
