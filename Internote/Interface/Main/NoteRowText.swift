import AppKit

/// The texts of a note row: the excerpt with its search matches in bold, and the line of details.
internal enum NoteRowText {
    /// The excerpt without the match markers, with the marked parts in the bold version of `font`.
    @MainActor
    internal static func excerpt(_ text: String, font: NSFont) -> NSAttributedString {
        let bold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        let result = NSMutableAttributedString()
        for (index, part) in text.components(separatedBy: NoteSummary.matchStart).enumerated() {
            let pieces = part.components(separatedBy: NoteSummary.matchEnd)
            // Every part but the first starts with a match, which ends at the first end marker.
            let isMatch = index > 0 && pieces.count > 1
            result.append(NSAttributedString(string: pieces[0], attributes: [.font: isMatch == true ? bold : font]))
            result.append(NSAttributedString(string: pieces.dropFirst().joined(), attributes: [.font: font]))
        }
        return result
    }

    /// Context, tags, checklist progress such as `2/3`, and the date relative to `now`, separated by middle dots.
    internal static func details(of note: NoteSummary, now: Date, locale: Locale = .current) -> String {
        var parts: [String] = []
        if let context = note.context {
            parts.append(context)
        }
        if note.tags.isEmpty == false {
            parts.append(note.tags.map { "#\($0)" }.joined(separator: " "))
        }
        if note.openTodos + note.doneTodos > 0 {
            parts.append("\(note.doneTodos)/\(note.openTodos + note.doneTodos)")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.locale = locale
        parts.append(formatter.localizedString(for: note.modified, relativeTo: now))
        return parts.joined(separator: " · ")
    }
}
