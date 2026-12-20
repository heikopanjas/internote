import AppKit
import Testing

@testable import Internote

@MainActor
struct SourceSettingsTests {
    @Test func triplicateIsTheStandardWhereInstalled() {
        #expect(SourceSettings.standard(families: ["System Mono", "Menlo", "Triplicate A Code"]).fontFamily == "Triplicate A Code")
        #expect(SourceSettings.standard(families: ["System Mono", "Menlo"]).fontFamily == "System Mono")
        #expect(
            SourceSettings.standard(families: [])
                == SourceSettings(fontFamily: "System Mono", textSize: .medium, lineSpacing: .normal, paragraphSpacing: .normal, characterSpacing: .normal))
    }

    @Test func theFamiliesAreMonospacedWithSFMonoFirst() {
        let families = SourceSettings.monospacedFamilies()
        #expect(families.first == "System Mono")
        #expect(families.contains("Menlo") == true)
        #expect(families.contains("Helvetica") == false)
        #expect(families.allSatisfy { $0.hasPrefix(".") == false })
        #expect(families.count == Set(families).count)
    }

    @Test func blankLinesCarryTheParagraphSpacing() {
        let settings = SourceSettings(fontFamily: "Menlo", paragraphSpacing: .relaxed, characterSpacing: .wide)
        let text = NSMutableAttributedString(string: "Eins\nZwei\n\nDrei")
        settings.style(text, in: NSRange(location: 0, length: text.length))
        func spacing(at location: Int) -> CGFloat? {
            return (text.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle)?.paragraphSpacing
        }
        #expect(spacing(at: 0) == 0)
        #expect(spacing(at: 10) == 6 * ParagraphSpacingLevel.relaxed.factor)
        #expect(spacing(at: 11) == 0)
        #expect(settings.blankLineSpacing == 9)
        let kern = text.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat
        #expect(kern == CharacterSpacing.wide.em * settings.font.pointSize)
        // Only the lines a range touches change.
        text.replaceCharacters(in: NSRange(location: 0, length: 4), with: "")
        settings.style(text, in: NSRange(location: 0, length: 0))
        #expect(spacing(at: 0) == 6 * ParagraphSpacingLevel.relaxed.factor)
    }

    @Test func fontAndAttributesFollowTheSettings() {
        let settings = SourceSettings(fontFamily: "Menlo", textSize: .large, lineSpacing: .loose)
        #expect(settings.font.familyName == "Menlo")
        #expect(abs(settings.font.pointSize - 13 * TextSize.large.scale) < 0.001)
        let paragraph = settings.attributes[.paragraphStyle] as? NSParagraphStyle
        #expect(paragraph?.lineHeightMultiple == LineSpacing.loose.lineHeightMultiple)
        #expect(settings.attributes[.foregroundColor] as? NSColor == .labelColor)
    }
}
