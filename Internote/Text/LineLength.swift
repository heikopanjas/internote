import AppKit

/// How long the lines of notes get in a wide window. The column stays in the middle.
internal enum LineLength: String, CaseIterable, Sendable {
    case narrow
    case normal
    case wide
    case full

    /// Ordinary English and German text, whose letters and spaces are together about as wide as those of a note. A single sentence can be
    /// off by a tenth.
    private static let sample = """
        The weather was fine when we left the house, and nobody thought of taking a coat along for the way back in the evening. We walked \
        down to the harbor, where the boats were coming in, and bought some bread and a piece of cheese for lunch. Das Wetter war schön, als \
        wir das Haus verließen, und niemand dachte daran, für den Rückweg am Abend einen Mantel mitzunehmen. Wir gingen zum Hafen hinunter, \
        wo gerade die Boote einliefen, und kauften Brot und ein Stück Käse zum Mittag.
        """

    internal var displayName: String {
        switch self {
            case .narrow:
                return String(localized: "Narrow")
            case .normal:
                return String(localized: "Normal")
            case .wide:
                return String(localized: "Wide")
            case .full:
                return String(localized: "Full Width")
        }
    }

    /// The characters of a full line, spaces included; nil for as many as fit.
    internal var characters: Int? {
        switch self {
            case .narrow:
                return 75
            case .normal:
                return 90
            case .wide:
                return 110
            case .full:
                return nil
        }
    }

    /// The width of a line with this many characters in this look, in whole points.
    internal static func width(characters: Int, font: NSFont, characterSpacing: Double) -> CGFloat {
        let sample = NSAttributedString(string: Self.sample, attributes: [.font: font, .kern: characterSpacing])
        return (sample.size().width / CGFloat(Self.sample.count) * CGFloat(characters)).rounded(.up)
    }
}
