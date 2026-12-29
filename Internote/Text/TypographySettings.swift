import AppKit
import IntertextStyle

/// The typeface for reading text: notes in the editor, the capture panel, and note titles in the list. Interface text keeps the
/// system font.
internal enum ReadingFont: String, CaseIterable, Sendable {
    case newYork = "new-york"
    case georgia
    case iowanOldStyle = "iowan-old-style"
    case charter
    case palatino
    case baskerville
    case hoeflerText = "hoefler-text"
    case sanFrancisco = "sf-pro"

    internal var displayName: String {
        switch self {
            case .newYork:
                return String(localized: "New York")
            case .georgia:
                return String(localized: "Georgia")
            case .iowanOldStyle:
                return String(localized: "Iowan Old Style")
            case .charter:
                return String(localized: "Charter")
            case .palatino:
                return String(localized: "Palatino")
            case .baskerville:
                return String(localized: "Baskerville")
            case .hoeflerText:
                return String(localized: "Hoefler Text")
            case .sanFrancisco:
                return String(localized: "SF Pro")
        }
    }

    /// The family name Intertext's themes use: the reserved `System Serif` and `System` for the system designs, New York and
    /// SF Pro, and the font's own family name for the others, which ship with macOS.
    internal var themeFamily: String {
        switch self {
            case .newYork:
                return "System Serif"
            case .georgia:
                return "Georgia"
            case .iowanOldStyle:
                return "Iowan Old Style"
            case .charter:
                return "Charter"
            case .palatino:
                return "Palatino"
            case .baskerville:
                return "Baskerville"
            case .hoeflerText:
                return "Hoefler Text"
            case .sanFrancisco:
                return "System"
        }
    }
}

/// One size for all text in notes, as a factor of the standard sizes.
internal enum TextSize: String, CaseIterable, Sendable {
    case small
    case medium
    case large
    case extraLarge = "extra-large"

    internal var displayName: String {
        switch self {
            case .small:
                return String(localized: "Small")
            case .medium:
                return String(localized: "Medium")
            case .large:
                return String(localized: "Large")
            case .extraLarge:
                return String(localized: "Extra Large")
        }
    }

    internal var scale: CGFloat {
        switch self {
            case .small:
                return 0.85
            case .medium:
                return 1
            case .large:
                return 1.15
            case .extraLarge:
                return 1.3
        }
    }
}

/// Figures in reading text: lining figures sit on the baseline like capitals, old-style figures rise and fall like lowercase letters.
internal enum FigureStyle: String, CaseIterable, Sendable {
    case lining
    case oldStyle = "old-style"

    internal var displayName: String {
        switch self {
            case .lining:
                return String(localized: "Lining")
            case .oldStyle:
                return String(localized: "Old-Style")
        }
    }

    /// The figures as Intertext's themes name them.
    internal var numberStyle: NumberStyle {
        switch self {
            case .lining:
                return .lining
            case .oldStyle:
                return .oldStyle
        }
    }
}

/// The line height of reading text, as a multiple of the font's line height.
internal enum LineSpacing: String, CaseIterable, Sendable {
    case compact
    case normal
    case relaxed
    case loose

    internal var displayName: String {
        switch self {
            case .compact:
                return String(localized: "Compact")
            case .normal:
                return String(localized: "Normal")
            case .relaxed:
                return String(localized: "Relaxed")
            case .loose:
                return String(localized: "Loose")
        }
    }

    internal var lineHeightMultiple: CGFloat {
        switch self {
            case .compact:
                return 1.1
            case .normal:
                return 1.3
            case .relaxed:
                return 1.45
            case .loose:
                return 1.6
        }
    }
}

/// The space between paragraphs and headings, as a factor of the standard spacing.
internal enum ParagraphSpacingLevel: String, CaseIterable, Sendable {
    case compact
    case normal
    case relaxed

    internal var displayName: String {
        switch self {
            case .compact:
                return String(localized: "Compact")
            case .normal:
                return String(localized: "Normal")
            case .relaxed:
                return String(localized: "Relaxed")
        }
    }

    internal var factor: CGFloat {
        switch self {
            case .compact:
                return 0.6
            case .normal:
                return 1
            case .relaxed:
                return 1.5
        }
    }
}

/// The space between the letters of reading text, as a fraction of the font size.
internal enum CharacterSpacing: String, CaseIterable, Sendable {
    case tight
    case normal
    case loose
    case wide

    internal var displayName: String {
        switch self {
            case .tight:
                return String(localized: "Tight")
            case .normal:
                return String(localized: "Normal")
            case .loose:
                return String(localized: "Loose")
            case .wide:
                return String(localized: "Wide")
        }
    }

    internal var em: CGFloat {
        switch self {
            case .tight:
                return -0.01
            case .normal:
                return 0
            case .loose:
                return 0.02
            case .wide:
                return 0.05
        }
    }
}

/// How paragraphs line up.
internal enum ReadingAlignment: String, CaseIterable, Sendable {
    case left
    case justified

    internal var displayName: String {
        switch self {
            case .left:
                return String(localized: "Left")
            case .justified:
                return String(localized: "Justified")
        }
    }

    /// The alignment as Intertext's themes name it.
    internal var textAlignment: TextAlignment {
        switch self {
            case .left:
                return .natural
            case .justified:
                return .justified
        }
    }
}

/// Every choice of the Typography settings. The standard settings give the look Internote was designed with.
///
/// A custom value replaces the choice from its menu, which stays for when the custom one is gone. The spacings are fractions of the text
/// size, so they grow with it.
internal struct TypographySettings: Equatable, Sendable {
    internal static let standard = TypographySettings()

    internal var readingFont = ReadingFont.newYork
    internal var textSize = TextSize.medium
    internal var figures = FigureStyle.lining
    internal var lineSpacing = LineSpacing.normal
    internal var paragraphSpacing = ParagraphSpacingLevel.normal
    internal var characterSpacing = CharacterSpacing.normal
    internal var alignment = ReadingAlignment.left
    internal var lineLength = LineLength.normal
    /// Hyphenation of paragraphs.
    internal var hyphenation = true
    /// Standard ligatures, such as fi and fl, in reading text.
    internal var ligatures = true
    internal var bullets = BulletStyle.bullet
    internal var checkboxes = CheckboxStyle.square
    internal var checkboxSize = CheckboxSize.medium
    /// Chosen with the paper, not in the Typography tab.
    internal var contrast = TextContrast.normal
    internal var customFont: CustomFont?
    /// In points.
    internal var customTextSize: Double?
    internal var customLineSpacing: CustomLineSpacing?
    internal var customParagraphSpacing: CustomParagraphSpacing?
    /// A fraction of the text size.
    internal var customCharacterSpacing: Double?

    /// The characters of a full line.
    internal var customLineLength: Int?

    internal static let textSizes = 8.0 ... 72.0
    internal static let lineLengths = 40 ... 160
    internal static let characterSpacings = -0.1 ... 0.3
    /// The medium text size, in points.
    private static let baseSize = 15.0
    /// The space after a paragraph at the medium size and normal spacing, in points.
    private static let baseParagraphSpacing = 6.0

    /// The size of ordinary text in points.
    internal var pointSize: Double {
        return self.customTextSize ?? Self.baseSize * Double(self.textSize.scale)
    }

    /// The text size as a factor of the medium one.
    internal var scale: Double {
        return self.pointSize / Self.baseSize
    }

    internal var fontFamily: String {
        return self.customFont?.family ?? self.readingFont.themeFamily
    }

    /// The spacing of lines in use. Setting it makes it a custom one, as with the other spacings below.
    internal var lines: CustomLineSpacing {
        get {
            return self.customLineSpacing ?? CustomLineSpacing(multiple: Double(self.lineSpacing.lineHeightMultiple))
        }
        set {
            self.customLineSpacing = newValue
        }
    }

    /// The spacing of paragraphs in use; only a custom one has space before them.
    internal var paragraphs: CustomParagraphSpacing {
        get {
            return self.customParagraphSpacing
                ?? CustomParagraphSpacing(before: 0, after: Double(self.paragraphSpacing.factor) * Self.baseParagraphSpacing / Self.baseSize)
        }
        set {
            self.customParagraphSpacing = newValue
        }
    }

    /// The characters of a full line in use; nil for as many as fit.
    internal var charactersPerLine: Int? {
        return self.customLineLength ?? self.lineLength.characters
    }

    /// The height of a line of ordinary text in points, with the usual proportions of a font.
    internal var lineHeight: Double {
        let lines = self.lines
        let least = max(lines.multiple * 1.2, lines.minimum)
        return (min(least, lines.maximum == 0 ? least : max(lines.maximum, lines.minimum)) + lines.between) * self.pointSize
    }

    /// The space around headings, as a factor of the standard one. It follows the paragraph spacing, but not all the way.
    internal var headingSpacingFactor: Double {
        return min(max(self.paragraphs.after * Self.baseSize / Self.baseParagraphSpacing, 0.7), 1.3)
    }

    /// The space around paragraphs, as a factor of the standard one at the medium size.
    internal var paragraphSpacingFactor: Double {
        return self.paragraphs.after * self.pointSize / Self.baseParagraphSpacing
    }

    /// The space between letters, as a fraction of the text size.
    internal var characterSpacingFraction: Double {
        get {
            return self.customCharacterSpacing ?? Double(self.characterSpacing.em)
        }
        set {
            self.customCharacterSpacing = newValue
        }
    }
}
