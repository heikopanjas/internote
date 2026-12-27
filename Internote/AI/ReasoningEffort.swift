import Foundation

/// How much a model reasons before it answers. The raw value is the name both providers use for the level.
internal enum ReasoningEffort: String, CaseIterable, Sendable {
    /// No reasoning. The case is not called `none`, which an optional effort would read as `nil`.
    case off = "none"
    case low
    case medium
    case high
    case extraHigh = "xhigh"
    case maximum = "max"

    internal var displayName: String {
        switch self {
            case .off:
                return String(localized: "None")
            case .low:
                return String(localized: "Low")
            case .medium:
                return String(localized: "Medium")
            case .high:
                return String(localized: "High")
            case .extraHigh:
                return String(localized: "Extra High")
            case .maximum:
                return String(localized: "Maximum")
        }
    }
}
