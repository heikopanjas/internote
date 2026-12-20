import AppKit
import IntertextStyle
import Testing

@testable import Internote

struct TypographySettingsTests {
    @Test func everyChoiceHasANameAndAValue() {
        #expect(ReadingFont.allCases.allSatisfy { $0.displayName.isEmpty == false && $0.themeFamily.isEmpty == false } == true)
        #expect(TextSize.allCases.map(\.scale) == [0.85, 1, 1.15, 1.3])
        #expect(TextSize.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
        #expect(FigureStyle.allCases.map(\.numberStyle) == [.lining, .oldStyle])
        #expect(FigureStyle.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
        #expect(LineSpacing.allCases.map(\.lineHeightMultiple) == [1.1, 1.3, 1.45, 1.6])
        #expect(LineSpacing.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
        #expect(ParagraphSpacingLevel.allCases.map(\.factor) == [0.6, 1, 1.5])
        #expect(ParagraphSpacingLevel.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
        #expect(CharacterSpacing.allCases.map(\.em) == [-0.01, 0, 0.02, 0.05])
        #expect(CharacterSpacing.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
        #expect(ReadingAlignment.allCases.map(\.textAlignment) == [.natural, .justified])
        #expect(ReadingAlignment.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
    }

    @Test func systemDesignsUseTheReservedFamilies() {
        #expect(ReadingFont.newYork.themeFamily == "System Serif")
        #expect(ReadingFont.sanFrancisco.themeFamily == "System")
        #expect(ReadingFont.charter.themeFamily == "Charter")
    }

    @Test func standardSettingsMatchInterdict() {
        let standard = TypographySettings.standard
        #expect(standard.readingFont == .newYork)
        #expect(standard.textSize == .medium)
        #expect(standard.figures == .lining)
        #expect(standard.hyphenation == true)
        #expect(standard.ligatures == true)
    }
}
