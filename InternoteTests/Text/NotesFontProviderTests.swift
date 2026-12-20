import AppKit
import IntertextStyle
import Testing

@testable import Internote

@MainActor
struct NotesFontProviderTests {
    let fonts = NotesFontProvider()

    @Test func reservedFamiliesAreTheSystemDesigns() {
        #expect(self.fonts.font(family: "System", size: 13).familyName == NSFont.systemFont(ofSize: 13).familyName)
        #expect(self.fonts.font(family: "System Mono", size: 13).isFixedPitch == true)
        let serif = self.fonts.font(family: "System Serif", size: 13)
        #expect(serif.familyName != NSFont.systemFont(ofSize: 13).familyName)
        #expect(serif.pointSize == 13)
    }

    @Test func installedFamiliesAndMissingOnes() {
        #expect(self.fonts.font(family: "Georgia", size: 14, weight: .bold).familyName == "Georgia")
        #expect(self.fonts.font(family: "No Such Family", size: 14) == NSFont.systemFont(ofSize: 14))
        let plain = NotesFontProvider(serifDesign: { _ in nil })
        #expect(plain.font(family: "System Serif", size: 14, weight: .semibold) == NSFont.systemFont(ofSize: 14, weight: .semibold))
    }

    @Test func fontsAreCachedByAllFourValues() {
        let first = self.fonts.font(family: "System", size: 15, weight: .medium, figures: .oldStyle)
        #expect(self.fonts.font(family: "System", size: 15, weight: .medium, figures: .oldStyle) === first)
        #expect(self.fonts.font(family: "System", size: 15, weight: .medium, figures: .lining) !== first)
    }

    @Test(arguments: [
        (FontWeight.ultraLight, NSFont.Weight.ultraLight), (.thin, .thin), (.light, .light), (.regular, .regular), (.medium, .medium), (.semibold, .semibold),
        (.bold, .bold), (.heavy, .heavy), (.black, .black)
    ])
    func weightsMapToAppKit(weight: FontWeight, appKit: NSFont.Weight) {
        #expect(NotesFontProvider.weight(weight) == appKit)
    }

    @Test func italicIsTheFamilysItalicOrTheUprightFont() {
        let provider = NotesFontProvider()
        let serif = provider.font(family: "System Serif", size: 15, italic: true)
        #expect(NotesFontProvider.isItalic(serif) == true)
        #expect(NotesFontProvider.isItalic(provider.font(family: "Menlo", size: 13, italic: true)) == true)
        // Monaco has no italic face: the upright font comes back, and the caller slants it.
        let monaco = provider.font(family: "Monaco", size: 13, italic: true)
        #expect(monaco.familyName == "Monaco")
        #expect(NotesFontProvider.isItalic(monaco) == false)
        #expect(NotesFontProvider.isItalic(provider.font(family: "System Serif", size: 15)) == false)
    }

    @Test func readingFontFollowsTheSettings() {
        var settings = TypographySettings()
        settings.readingFont = .sanFrancisco
        settings.textSize = .large
        #expect(abs(self.fonts.readingFont(settings, size: 20).pointSize - 23) < 0.001)
        #expect(NotesFontProvider.shared.readingFont(.standard, size: 15).pointSize == 15)
    }
}
