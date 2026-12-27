import AppKit
import IntertextStyle

/// A reading font chosen in the system's Fonts window, by the name of its face, such as `HelveticaNeue-Light`. The theme takes the family
/// from it, and the weight and slant of ordinary text.
internal struct CustomFont: Equatable, Sendable {
    /// The PostScript name, which is what the settings store.
    internal let name: String
    internal let family: String
    internal let weight: FontWeight
    internal let isItalic: Bool

    private static let weights: [FontWeight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]

    /// Nil for a font that isn't installed, and for the system's own, whose names start with a dot and can't be asked for by name.
    internal init?(name: String) {
        guard name.hasPrefix(".") == false, let font = NSFont(name: name, size: NSFont.systemFontSize), let family = font.familyName,
            let traits = font.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any], let weight = traits[.weight] as? CGFloat
        else {
            return nil
        }
        self.name = name
        self.family = family
        self.weight = Self.weight(nearest: weight)
        self.isItalic = NotesFontProvider.isItalic(font)
    }

    private static func weight(nearest value: CGFloat) -> FontWeight {
        return Self.weights.reduce(.regular) { best, weight in
            return abs(NotesFontProvider.weight(weight).rawValue - value) < abs(NotesFontProvider.weight(best).rawValue - value) ? weight : best
        }
    }
}
