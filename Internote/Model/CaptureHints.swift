/// Where the New Note panel shows its keyboard shortcuts.
internal enum CaptureHints: String, CaseIterable, Sendable {
    case hide
    case top
    case bottom

    internal var displayName: String {
        switch self {
            case .hide:
                return String(localized: "Hide")
            case .top:
                return String(localized: "Top")
            case .bottom:
                return String(localized: "Bottom")
        }
    }
}
