import AppKit
import CoreText
import IntertextStyle

/// Turns Intertext's family, size, weight, figures, and italic into fonts, cached by all five.
///
/// The reserved families name the system designs: `System` is SF Pro, `System Serif` New York, `System Mono` SF Mono. Every
/// other name is a family as installed; a family that can't be found falls back to the system font.
@MainActor
internal final class NotesFontProvider {
    internal static let shared = NotesFontProvider()

    private struct Key: Hashable {
        let family: String
        let size: Double
        let weight: FontWeight
        let figures: NumberStyle
        let italic: Bool
    }

    private var cache: [Key: NSFont] = [:]
    /// Turns the system font's descriptor into the serif design; replaceable in tests.
    private let serifDesign: (NSFontDescriptor) -> NSFontDescriptor?

    internal init(serifDesign: @escaping (NSFontDescriptor) -> NSFontDescriptor? = { $0.withDesign(.serif) }) {
        self.serifDesign = serifDesign
    }

    /// The font; `italic` asks for the family's italic, and a family without one gives its upright font, which
    /// `isItalic(_:)` tells apart, so the caller can slant it instead.
    internal func font(family: String, size: Double, weight: FontWeight = .regular, figures: NumberStyle = .lining, italic: Bool = false) -> NSFont {
        let key = Key(family: family, size: size, weight: weight, figures: figures, italic: italic)
        if let cached = self.cache[key] {
            return cached
        }
        let font = self.make(key)
        self.cache[key] = font
        return font
    }

    private func make(_ key: Key) -> NSFont {
        let size = CGFloat(key.size)
        let weight = Self.weight(key.weight)
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let descriptor: NSFontDescriptor?
        switch key.family {
            case "System":
                descriptor = system.fontDescriptor
            case "System Serif":
                descriptor = self.serifDesign(system.fontDescriptor)
            case "System Mono":
                descriptor = NSFont.monospacedSystemFont(ofSize: size, weight: weight).fontDescriptor
            default:
                descriptor = NSFontDescriptor(fontAttributes: [.family: key.family, .traits: [NSFontDescriptor.TraitKey.weight: weight]])
        }
        let selector = key.figures == .oldStyle ? kLowerCaseNumbersSelector : kUpperCaseNumbersSelector
        let figures: [NSFontDescriptor.FeatureKey: Int] = [.typeIdentifier: kNumberCaseType, .selectorIdentifier: selector]
        let font = descriptor.flatMap { NSFont(descriptor: $0.addingAttributes([.featureSettings: [figures]]), size: size) } ?? system
        guard key.italic == true else {
            return font
        }
        let italic = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.italic))
        return NSFont(descriptor: italic, size: size).flatMap { Self.isItalic($0) == true ? $0 : nil } ?? font
    }

    /// The font with figures of one width, so numbers below each other line up.
    nonisolated internal static func withTabularFigures(_ font: NSFont) -> NSFont? {
        let features = (font.fontDescriptor.object(forKey: .featureSettings) as? [[NSFontDescriptor.FeatureKey: Int]]) ?? []
        let tabular: [NSFontDescriptor.FeatureKey: Int] = [.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: features + [tabular]]), size: font.pointSize)
    }

    /// Whether the font is an italic face.
    nonisolated internal static func isItalic(_ font: NSFont) -> Bool {
        return font.fontDescriptor.symbolicTraits.contains(.italic)
    }

    nonisolated internal static func weight(_ weight: FontWeight) -> NSFont.Weight {
        switch weight {
            case .ultraLight:
                return .ultraLight
            case .thin:
                return .thin
            case .light:
                return .light
            case .regular:
                return .regular
            case .medium:
                return .medium
            case .semibold:
                return .semibold
            case .bold:
                return .bold
            case .heavy:
                return .heavy
            case .black:
                return .black
        }
    }
}
