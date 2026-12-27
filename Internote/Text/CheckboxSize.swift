import Foundation

/// The size of drawn checkboxes, as a factor of the text beside them.
internal enum CheckboxSize: String, CaseIterable, Sendable {
    case small
    case medium
    case large

    internal var displayName: String {
        switch self {
            case .small:
                return String(localized: "Small")
            case .medium:
                return String(localized: "Medium")
            case .large:
                return String(localized: "Large")
        }
    }

    internal var scale: CGFloat {
        switch self {
            case .small:
                return 0.8
            case .medium:
                return 1
            case .large:
                return 1.2
        }
    }
}
