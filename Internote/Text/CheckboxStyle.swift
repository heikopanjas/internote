import Foundation

/// The shape of checkboxes in lists, by its system symbol; the note's file always has `[ ]`, `[X]`, and `[-]`.
internal enum CheckboxStyle: String, CaseIterable, Sendable {
    case seal
    case bubble
    case circle
    case square
    case diamond
    case app
    case asTyped = "as-typed"

    internal var displayName: String {
        switch self {
            case .seal:
                return String(localized: "Seal")
            case .bubble:
                return String(localized: "Bubble")
            case .circle:
                return String(localized: "Circle")
            case .square:
                return String(localized: "Square")
            case .diamond:
                return String(localized: "Diamond")
            case .app:
                return String(localized: "App Icon")
            case .asTyped:
                return String(localized: "As Typed")
        }
    }

    /// The system symbol of the empty shape; nil for the characters in the text.
    internal var symbolName: String? {
        return self == .asTyped ? nil : self.rawValue
    }
}
