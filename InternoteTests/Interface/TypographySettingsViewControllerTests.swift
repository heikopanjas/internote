import AppKit
import Testing

@testable import Internote

@MainActor
struct TypographySettingsViewControllerTests {
    static let changed = TypographySettings(
        readingFont: .charter, textSize: .large, figures: .oldStyle, lineSpacing: .loose, paragraphSpacing: .compact, characterSpacing: .tight,
        alignment: .justified, lineLength: .wide, hyphenation: false, ligatures: false, bullets: .byLevel, checkboxes: .circle, checkboxSize: .large)

    let preferences = Preferences(store: KeyValueStoreDouble())
    let fontChooser = FontChooserStub()

    func makeController() -> TypographySettingsViewController {
        let controller = TypographySettingsViewController(preferences: self.preferences, fontChooser: self.fontChooser)
        _ = controller.view
        return controller
    }

    @Test func paneIsNamedAndArchivesAreRefused() {
        #expect(TypographySettingsViewController(coder: NSCoder()) == nil)
        #expect(self.makeController().paneTitle == "Typography")
        #expect(self.makeController().paneSymbolName == "textformat")
    }

    @Test func controlsShowTheStandardSettings() {
        let controller = self.makeController()
        #expect(controller.popUps.map(\.titleOfSelectedItem) == ["New York", "Medium", "Lining", "Normal", "Normal", "Normal", "Left", "Normal", "• Bullet", "Square", "Medium"])
        #expect(controller.hyphenationCheckbox.state == .on)
        #expect(controller.restoreDefaultsButton.isEnabled == false)
        let georgia = controller.readingFontPopUp.item(withTitle: "Georgia")?.attributedTitle
        #expect((georgia?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.familyName == "Georgia")
    }

    @Test func changesAreSavedShownAndReported() {
        let controller = self.makeController()
        var changes = 0
        controller.onChange = { changes += 1 }
        controller.readingFontPopUp.selectItem(withTitle: "Charter")
        controller.textSizePopUp.selectItem(withTitle: "Large")
        controller.ligaturesCheckbox.state = .off
        controller.settingChanged(controller.textSizePopUp)
        let saved = self.preferences.typographySettings
        #expect(saved.readingFont == .charter)
        #expect(saved.textSize == .large)
        #expect(saved.ligatures == false)
        #expect(changes == 1)
        #expect(controller.restoreDefaultsButton.isEnabled == true)
        let heading = controller.previewView.attributedString().attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        #expect(heading?.familyName == "Charter")
    }

    @Test func aPresetSetsTheWholeLookAtOnce() throws {
        self.preferences.typographySettings = Self.changed
        let controller = self.makeController()
        let menu = controller.presetPopUp
        #expect(menu.itemTitles == ["Standard", "Book", "Modern", "Compact", "Custom"])
        // Custom says that it is none of them, and can't be picked.
        #expect(menu.titleOfSelectedItem == "Custom")
        #expect(menu.lastItem?.isEnabled == false)
        #expect(menu.lastItem?.isHidden == false)
        var changes = 0
        controller.onChange = { changes += 1 }
        controller.presetChosen(menu)
        #expect(changes == 0)
        controller.readingFontPopUp.select(controller.readingFontPopUp.lastItem)
        controller.settingChanged(controller.readingFontPopUp)
        #expect(self.fontChooser.shown != nil)
        menu.selectItem(withTitle: "Book")
        NSApplication.shared.sendAction(try #require(menu.action), to: menu.target, from: menu)
        #expect(changes == 1)
        #expect(self.fontChooser.shown == nil)
        let saved = self.preferences.typographySettings
        #expect(saved == TypographyPreset.book.applied(to: Self.changed))
        #expect(menu.titleOfSelectedItem == "Book")
        #expect(menu.lastItem?.isHidden == true)
        #expect(controller.readingFontPopUp.titleOfSelectedItem == "Iowan Old Style")
        #expect(controller.bulletsPopUp.titleOfSelectedItem == Self.changed.bullets.displayName)
        // One other value makes it a look of the user's own.
        controller.lineSpacingPopUp.selectItem(withTitle: "Loose")
        controller.settingChanged(controller.lineSpacingPopUp)
        #expect(menu.titleOfSelectedItem == "Custom")
        controller.restoreDefaults(nil)
        #expect(menu.titleOfSelectedItem == "Standard")
    }

    @Test func restoreDefaultsAndMenusWithoutSelection() {
        self.preferences.typographySettings = Self.changed
        let controller = self.makeController()
        for popUp in controller.popUps {
            popUp.removeAllItems()
        }
        controller.settingChanged(nil)
        #expect(self.preferences.typographySettings == Self.changed)
        controller.restoreDefaults(nil)
        #expect(self.preferences.typographySettings == .standard)
    }

    @Test func checkboxesAsTypedHaveNoSize() {
        let controller = self.makeController()
        #expect(controller.checkboxSizePopUp.isEnabled == true)
        controller.checkboxesPopUp.selectItem(withTitle: "As Typed")
        controller.settingChanged(controller.checkboxesPopUp)
        #expect(controller.checkboxSizePopUp.isEnabled == false)
    }

    @Test func theMenusEndWithCustomAfterASeparator() {
        let controller = self.makeController()
        let menus = [
            controller.readingFontPopUp, controller.textSizePopUp, controller.lineSpacingPopUp, controller.paragraphSpacingPopUp, controller.characterSpacingPopUp,
            controller.lineLengthPopUp
        ]
        #expect(menus.map { $0.lastItem?.title } == ["Custom…", "Custom…", "Custom…", "Custom…", "Custom…", "Custom"])
        #expect(menus.allSatisfy { $0.item(at: $0.numberOfItems - 2)?.isSeparatorItem == true } == true)
        #expect(controller.alignmentPopUp.lastItem?.title == "Justified")
    }

    @Test func aCustomLineLengthHasASliderBelowTheMenu() {
        let controller = self.makeController()
        #expect(controller.lineLengthSlider.isHiddenOrHasHiddenAncestor == true)
        controller.lineLengthPopUp.selectItem(withTitle: "Custom")
        controller.settingChanged(controller.lineLengthPopUp)
        // It starts with the length in use.
        #expect(controller.lineLengthSlider.isHiddenOrHasHiddenAncestor == false)
        #expect(controller.lineLengthSlider.integerValue == 90)
        controller.lineLengthSlider.integerValue = 125
        controller.lineLengthChanged(controller.lineLengthSlider)
        #expect(self.preferences.typographySettings.customLineLength == 125)
        #expect(controller.lineLengthLabel.stringValue == "125 characters")
        controller.settingChanged(nil)
        #expect(self.preferences.typographySettings.customLineLength == 125)
        controller.lineLengthPopUp.selectItem(withTitle: "Full Width")
        controller.settingChanged(controller.lineLengthPopUp)
        #expect(self.preferences.typographySettings.customLineLength == nil)
        #expect(controller.lineLengthSlider.isHiddenOrHasHiddenAncestor == true)
        controller.lineLengthPopUp.selectItem(withTitle: "Custom")
        controller.settingChanged(controller.lineLengthPopUp)
        #expect(self.preferences.typographySettings.customLineLength == 160)
    }

    @Test func customSpacingsComeFromOneSheet() async throws {
        let controller = self.makeController()
        let window = NSWindow(contentViewController: controller)
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        for popUp in [controller.lineSpacingPopUp, controller.paragraphSpacingPopUp, controller.characterSpacingPopUp] {
            popUp.select(popUp.lastItem)
            controller.settingChanged(popUp)
            // Until something changes, the menu shows what it did.
            #expect(popUp.titleOfSelectedItem == "Normal")
            let sheet = try #require(controller.presentedViewControllers?.first as? SpacingSheetController)
            sheet.finish(nil)
            #expect(await waitUntil { controller.presentedViewControllers?.isEmpty != false } == true)
        }
        controller.lineSpacingPopUp.select(controller.lineSpacingPopUp.lastItem)
        controller.settingChanged(controller.lineSpacingPopUp)
        let sheet = try #require(controller.presentedViewControllers?.first as? SpacingSheetController)
        // As large as its content.
        #expect(await waitUntil { controller.presentedViewControllers?.first?.view.frame.size == sheet.view.fittingSize } == true)
        #expect(sheet.view.frame.width > 300)
        sheet.afterField.onChange(0.8)
        #expect(controller.paragraphSpacingPopUp.titleOfSelectedItem == "Custom: 12 pt…")
        #expect(controller.lineSpacingPopUp.titleOfSelectedItem == "Normal")
        sheet.multipleField.onChange(2)
        #expect(controller.lineSpacingPopUp.titleOfSelectedItem == "Custom: 2×…")
        sheet.charactersField.onChange(0.03)
        #expect(controller.characterSpacingPopUp.titleOfSelectedItem == "Custom: 3 %…")
        sheet.finish(nil)
        // Another setting leaves them alone, and a choice from the menu ends its own.
        controller.settingChanged(nil)
        #expect(self.preferences.typographySettings.customCharacterSpacing == 0.03)
        controller.paragraphSpacingPopUp.selectItem(withTitle: "Relaxed")
        controller.settingChanged(controller.paragraphSpacingPopUp)
        #expect(self.preferences.typographySettings.customParagraphSpacing == nil)
        #expect(self.preferences.typographySettings.customLineSpacing == CustomLineSpacing(multiple: 2))
    }

    @Test func aCustomFontComesFromTheFontsWindow() throws {
        let controller = self.makeController()
        controller.readingFontPopUp.selectItem(withTitle: "Georgia")
        controller.settingChanged(controller.readingFontPopUp)
        #expect(self.preferences.typographySettings.readingFont == .georgia)
        controller.readingFontPopUp.select(controller.readingFontPopUp.lastItem)
        controller.settingChanged(controller.readingFontPopUp)
        // Until a font is picked, everything stays.
        #expect(controller.readingFontPopUp.titleOfSelectedItem == "Georgia")
        #expect(self.fontChooser.shown?.familyName == "Georgia")
        #expect(self.fontChooser.shown?.pointSize == 15)
        self.fontChooser.pick(try #require(NSFont(name: "HelveticaNeue-Light", size: 15)))
        #expect(self.preferences.typographySettings.customFont?.name == "HelveticaNeue-Light")
        #expect(self.preferences.typographySettings.customTextSize == nil)
        #expect(controller.readingFontPopUp.titleOfSelectedItem == "Custom: Helvetica Neue…")
        self.fontChooser.pick(try #require(NSFont(name: "HelveticaNeue-Light", size: 100)))
        #expect(self.preferences.typographySettings.customTextSize == 72)
        self.fontChooser.pick(try #require(NSFont(name: "HelveticaNeue-Light", size: 20)))
        #expect(self.preferences.typographySettings.customTextSize == 20)
        #expect(controller.textSizePopUp.titleOfSelectedItem == "Custom: 20 pt…")
        // An open window follows a size from the menu, whose Custom opens the window too.
        controller.textSizePopUp.selectItem(withTitle: "Large")
        controller.settingChanged(controller.textSizePopUp)
        #expect(self.preferences.typographySettings.customTextSize == nil)
        #expect(self.fontChooser.shown?.pointSize == 17.25)
        #expect(self.fontChooser.shown?.fontName == "HelveticaNeue-Light")
        controller.textSizePopUp.select(controller.textSizePopUp.lastItem)
        controller.settingChanged(controller.textSizePopUp)
        #expect(controller.textSizePopUp.titleOfSelectedItem == "Large")
        #expect(self.preferences.typographySettings.customFont?.name == "HelveticaNeue-Light")
        // A choice from the menu ends the custom font and closes the window, as leaving the tab does.
        let closed = self.fontChooser.closeCount
        controller.readingFontPopUp.selectItem(withTitle: "Charter")
        controller.settingChanged(controller.readingFontPopUp)
        #expect(self.preferences.typographySettings.customFont == nil)
        #expect(self.preferences.typographySettings.readingFont == .charter)
        #expect(self.fontChooser.shown == nil)
        controller.viewWillDisappear()
        #expect(self.fontChooser.closeCount == closed + 2)
    }

    @Test func previewKeepsItsMarginsInTheWindow() {
        let controller = self.makeController()
        controller.view.layoutSubtreeIfNeeded()
        #expect(controller.previewView.frame.width > 400)
        #expect(controller.previewView.textContainerInset == SettingsLayout.previewInset)
    }

    @Test func previewShowsTheSampleNote() {
        let preview = TypographySettingsViewController.preview(.standard).string
        #expect(preview.hasPrefix("* Wochenendeinkauf") == true)
        #expect(preview.contains("Kartoffeln, 2 kg") == true)
    }

    @Test func refreshWaitsForTheView() {
        let controller = TypographySettingsViewController(preferences: self.preferences, fontChooser: self.fontChooser)
        controller.refresh()
        #expect(controller.isViewLoaded == false)
    }
}
