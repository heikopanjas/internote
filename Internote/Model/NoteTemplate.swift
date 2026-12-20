import Foundation

/// The org file of a new note, in the shape Emacs and org-roam read unchanged:
///
/// ```org
/// :PROPERTIES:
/// :ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
/// :CREATED:  [2026-12-20 Sun 15:27]
/// :END:
/// #+TITLE: Wochenendeinkauf
/// #+CATEGORY: Haushalt
/// #+FILETAGS: :einkauf:wochenende:
///
/// - [ ] Milch
/// ```
///
/// `#+CATEGORY:` and `#+FILETAGS:` are left out when empty, the body and its blank line when there is none.
internal enum NoteTemplate {
    private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    internal static func text(id: String, created: Date, draft: CaptureDraft, calendar: Calendar = .current) -> String {
        var lines = [":PROPERTIES:", ":ID:       \(id)", ":CREATED:  \(Self.timestamp(created, calendar: calendar))", ":END:", "#+TITLE: \(draft.title)"]
        if let context = draft.trimmedContext {
            lines.append("#+CATEGORY: \(context)")
        }
        let tags = draft.orgTags
        if tags.isEmpty == false {
            lines.append("#+FILETAGS: :\(tags.joined(separator: ":")):")
        }
        if draft.body.isEmpty == false {
            lines += ["", draft.body]
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// An inactive org timestamp with an English weekday, such as `[2026-12-20 Sun 15:27]`.
    internal static func timestamp(_ date: Date, calendar: Calendar = .current) -> String {
        let part = { (component: Calendar.Component) -> Int in
            return calendar.component(component, from: date)
        }
        let weekday = Self.weekdays[(part(.weekday) - 1) % 7]
        return String(format: "[%04d-%02d-%02d %@ %02d:%02d]", part(.year), part(.month), part(.day), weekday, part(.hour), part(.minute))
    }
}
