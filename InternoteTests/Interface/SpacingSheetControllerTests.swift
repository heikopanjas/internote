import AppKit
import Testing

@testable import Internote

@MainActor
struct SpacingSheetControllerTests {
    @Test func theFieldsShowTheValuesInUse() {
        let settings = TypographySettings(textSize: .large, lineSpacing: .relaxed, characterSpacing: .loose)
        let sheet = SpacingSheetController(settings: settings) { _ in }
        _ = sheet.view
        #expect(sheet.multipleField.stepper.doubleValue == 1.45)
        #expect([sheet.minimumField, sheet.maximumField, sheet.betweenField, sheet.beforeField].allSatisfy { $0.stepper.doubleValue == 0 } == true)
        // In points of the size in use.
        #expect(abs(sheet.afterField.stepper.doubleValue - 6.9) < 0.0001)
        #expect(sheet.charactersField.stepper.doubleValue == 2)
        #expect(SpacingSheetController(coder: NSCoder()) == nil)
    }

    @Test func changesAreReportedAtOnceAndOnlyTheirSpacingBecomesCustom() {
        var reported = TypographySettings()
        let sheet = SpacingSheetController(settings: TypographySettings()) { reported = $0 }
        _ = sheet.view
        sheet.minimumField.stepper.doubleValue = 30
        sheet.minimumField.stepped(nil)
        #expect(reported.customLineSpacing == CustomLineSpacing(multiple: 1.3, minimum: 2))
        #expect(reported.customParagraphSpacing == nil)
        sheet.beforeField.onChange(0.5)
        #expect(reported.customParagraphSpacing == CustomParagraphSpacing(before: 0.5, after: 0.4))
        #expect(reported.customCharacterSpacing == nil)
        sheet.charactersField.onChange(0.01)
        sheet.maximumField.onChange(3)
        sheet.betweenField.onChange(0.1)
        #expect(reported.customLineSpacing == CustomLineSpacing(multiple: 1.3, minimum: 2, maximum: 3, between: 0.1))
        #expect(reported.customCharacterSpacing == 0.01)
    }

    @Test func cancelBringsEverythingBack() {
        var reported: [TypographySettings] = []
        let settings = TypographySettings(lineSpacing: .loose)
        let sheet = SpacingSheetController(settings: settings) { reported.append($0) }
        _ = sheet.view
        sheet.multipleField.onChange(2)
        sheet.cancelButton.performClick(nil)
        #expect(reported.last == settings)
        sheet.okButton.performClick(nil)
        #expect(reported.count == 2)
    }
}
