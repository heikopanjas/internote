import Foundation

/// A new note's file name: `YYYYMMDDTHHMMSS-<slug>.org` from the local capture time and the title.
///
/// The slug is the title folded to ASCII (`ü` → `ue`, `ß` → `ss`), lowercased, with every run of other characters replaced by
/// one `-`, at most 40 characters. A title change later never renames the file.
internal struct NoteFileName: Equatable, Sendable {
    internal static let maximumSlugLength = 40

    /// The name without extension and clash number.
    internal let stem: String

    internal init(date: Date, title: String, timeZone: TimeZone = .current) {
        let calendar = OrgTimestamp.calendar(in: timeZone)
        let numbers = [Calendar.Component.year, .month, .day, .hour, .minute, .second].map { calendar.component($0, from: date) }
        let stamp = String(format: "%04d%02d%02dT%02d%02d%02d", numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5])
        let slug = Self.slug(title)
        self.stem = slug.isEmpty == true ? stamp : "\(stamp)-\(slug)"
    }

    /// The file name for the given attempt: the first is the plain name, later ones add `-2`, `-3`, … for clashes.
    internal func name(attempt: Int) -> String {
        return attempt <= 1 ? "\(self.stem).org" : "\(self.stem)-\(attempt).org"
    }

    internal static func slug(_ title: String) -> String {
        let replacements: [Character: String] = ["ä": "ae", "ö": "oe", "ü": "ue", "Ä": "Ae", "Ö": "Oe", "Ü": "Ue", "ß": "ss", "ẞ": "SS"]
        let folded = title.map { replacements[$0] ?? String($0) }.joined().folding(options: .diacriticInsensitive, locale: nil).lowercased()
        var slug = ""
        for scalar in folded.unicodeScalars {
            if scalar.isASCII == true, CharacterSet.alphanumerics.contains(scalar) == true {
                slug.unicodeScalars.append(scalar)
            }
            else if slug.isEmpty == false, slug.hasSuffix("-") == false {
                slug += "-"
            }
        }
        return String(String(slug.prefix(Self.maximumSlugLength)).trimmingCharacters(in: CharacterSet(charactersIn: "-")))
    }
}
