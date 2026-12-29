import Foundation

/// The size of the text in the popup for properties.
internal enum PropertiesTextSize: String, CaseIterable, Sendable {
    case sidebar
    case small
    case medium
    case large

    /// The sidebar's three sizes; nil to follow the sidebar.
    internal var pointSize: CGFloat? {
        switch self {
            case .sidebar:
                return nil
            case .small:
                return 11
            case .medium:
                return 13
            case .large:
                return 15
        }
    }

    internal var displayName: String {
        switch self {
            case .sidebar:
                return String(localized: "Like the Sidebar")
            case .small:
                return String(localized: "Small")
            case .medium:
                return String(localized: "Medium")
            case .large:
                return String(localized: "Large")
        }
    }
}
