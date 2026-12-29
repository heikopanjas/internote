/// A complete look for notes: the font, its size and figures, the spacings, the alignment, and the line length, tuned to each other.
internal enum TypographyPreset: String, CaseIterable, Sendable {
    /// The look Internote was designed with.
    case standard
    case book
    case modern
    case compact

    internal var displayName: String {
        switch self {
            case .standard:
                return String(localized: "Standard")
            case .book:
                return String(localized: "Book")
            case .modern:
                return String(localized: "Modern")
            case .compact:
                return String(localized: "Compact")
        }
    }

    private var settings: TypographySettings {
        var settings = TypographySettings.standard
        switch self {
            case .standard:
                break
            case .book:
                settings.readingFont = .iowanOldStyle
                settings.figures = .oldStyle
                // The font has much space between its lines already.
                settings.lineSpacing = .compact
                settings.paragraphSpacing = .compact
                settings.alignment = .justified
                settings.lineLength = .narrow
            case .modern:
                settings.readingFont = .sanFrancisco
                settings.lineSpacing = .relaxed
                settings.paragraphSpacing = .relaxed
            case .compact:
                settings.readingFont = .charter
                settings.textSize = .small
                settings.lineSpacing = .compact
                settings.paragraphSpacing = .compact
                settings.lineLength = .wide
        }
        return settings
    }

    /// The settings with this look. Bullets and checkboxes stay: they are a matter of taste in every look. So does the contrast, which
    /// belongs to the paper.
    internal func applied(to settings: TypographySettings) -> TypographySettings {
        var changed = self.settings
        changed.bullets = settings.bullets
        changed.checkboxes = settings.checkboxes
        changed.checkboxSize = settings.checkboxSize
        changed.contrast = settings.contrast
        return changed
    }

    /// The preset these settings are, whatever their bullets and checkboxes; nil when anything else was changed.
    internal static func matching(_ settings: TypographySettings) -> TypographyPreset? {
        return Self.allCases.first { $0.applied(to: settings) == settings }
    }
}
