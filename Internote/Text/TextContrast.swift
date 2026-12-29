import AppKit

/// How dark a note's text is. Text that is dimmed on purpose, such as a done item, stays as it is.
internal enum TextContrast: String, CaseIterable, Sendable {
    case soft
    case normal
    case strong

    internal var displayName: String {
        switch self {
            case .soft:
                return String(localized: "Soft")
            case .normal:
                return String(localized: "Normal")
            case .strong:
                return String(localized: "Strong")
        }
    }

    internal var textColor: NSColor {
        switch self {
            case .soft:
                return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.72)
            case .normal:
                return .labelColor
            case .strong:
                return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        }
    }
}
