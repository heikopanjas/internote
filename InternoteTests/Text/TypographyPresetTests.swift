import Testing

@testable import Internote

struct TypographyPresetTests {
    @Test(arguments: TypographyPreset.allCases)
    func aPresetIsRecognizedAndKeepsBulletsAndCheckboxes(preset: TypographyPreset) {
        var settings = TypographySettings(bullets: .byLevel, checkboxes: .circle, checkboxSize: .large)
        settings.customTextSize = 21
        settings.customLineLength = 60
        settings.customCharacterSpacing = 0.1
        #expect(TypographyPreset.matching(settings) == nil)
        let look = preset.applied(to: settings)
        #expect(TypographyPreset.matching(look) == preset)
        #expect(look.bullets == .byLevel)
        #expect(look.checkboxes == .circle)
        #expect(look.checkboxSize == .large)
        #expect(look.customTextSize == nil)
        #expect(look.customLineLength == nil)
        #expect(look.customCharacterSpacing == nil)
        var changed = look
        changed.hyphenation.toggle()
        #expect(TypographyPreset.matching(changed) == nil)
    }

    @Test func theStandardPresetIsTheDesignedLook() {
        #expect(TypographyPreset.matching(.standard) == .standard)
        #expect(TypographyPreset.standard.applied(to: .standard) == .standard)
        #expect(TypographyPreset.allCases.map(\.displayName) == ["Standard", "Book", "Modern", "Compact"])
    }

    /// Also that no two of them are the same.
    @Test func everyPresetHasAFontOfItsOwn() {
        #expect(Set(TypographyPreset.allCases.map { $0.applied(to: .standard).fontFamily }).count == 4)
    }
}
