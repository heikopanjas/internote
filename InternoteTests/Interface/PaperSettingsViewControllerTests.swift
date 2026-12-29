import AppKit
import Testing

@testable import Internote

@MainActor
struct PaperSettingsViewControllerTests {
    let preferences = Preferences(store: KeyValueStoreDouble())

    func make() -> PaperSettingsViewController {
        let pane = PaperSettingsViewController(preferences: self.preferences)
        pane.refresh()
        _ = pane.view
        return pane
    }

    @Test func paneIsThePaperTab() {
        let pane = self.make()
        #expect(pane.paneTitle == "Paper")
        #expect(NSImage.symbol(pane.paneSymbolName) != nil)
        #expect(PaperSettingsViewController(coder: NSCoder()) == nil)
        #expect(PaperPreviewView(coder: NSCoder()) == nil)
        pane.onChange()
    }

    /// Single areas start from the tone the whole window had.
    @Test func oneToneOrOneForEachArea() {
        let pane = self.make()
        var changes = 0
        pane.onChange = { changes += 1 }
        #expect(pane.areaPopUp.titleOfSelectedItem == "The Whole Window")
        #expect(pane.pagePopUp.itemTitles == PaperTone.allCases.map(\.displayName))
        // Each with its color.
        #expect(Set(pane.pagePopUp.itemArray.compactMap { $0.image?.tiffRepresentation }).count == PaperTone.allCases.count)
        #expect(pane.pageLabel.stringValue == "Tone:")
        #expect(pane.titleBarPopUp.isHiddenOrHasHiddenAncestor == true)
        pane.pagePopUp.selectItem(withTitle: "Sepia")
        pane.settingChanged(pane.pagePopUp)
        #expect(self.preferences.paperSettings == PaperSettings(page: .sepia))
        pane.areaPopUp.selectItem(withTitle: "Single Areas")
        pane.settingChanged(pane.areaPopUp)
        #expect(pane.pageLabel.stringValue == "Page:")
        #expect(pane.titleBarPopUp.isHiddenOrHasHiddenAncestor == false)
        #expect([pane.pagePopUp, pane.titleBarPopUp, pane.sidebarPopUp].map(\.titleOfSelectedItem) == ["Sepia", "Sepia", "Sepia"])
        pane.sidebarPopUp.selectItem(withTitle: "Gray")
        pane.settingChanged(pane.sidebarPopUp)
        let paper = PaperSettings(isWholeWindow: false, page: .sepia, titleBar: .sepia, sidebar: .gray)
        #expect(self.preferences.paperSettings == paper)
        #expect(pane.preview.paper == paper)
        #expect(pane.preview.textView.backgroundColor == PaperTone.sepia.page)
        #expect(changes == 3)
    }

    @Test func theContrastIsTheTextsAndTheSources() {
        let pane = self.make()
        pane.contrastPopUp.selectItem(withTitle: "Strong")
        pane.settingChanged(pane.contrastPopUp)
        #expect(self.preferences.typographySettings.contrast == .strong)
        #expect(self.preferences.sourceSettings.contrast == .strong)
        #expect(pane.preview.textView.textStorage?.attribute(.foregroundColor, at: 2, effectiveRange: nil) as? NSColor == TextContrast.strong.textColor)
        #expect(TextContrast.allCases.map(\.displayName) == ["Soft", "Normal", "Strong"])
    }

    /// The other tabs keep it, also when they go back to their defaults, and show their previews on the paper.
    @Test func theOtherTabsLeaveItAlone() {
        self.preferences.typographySettings = TypographySettings(textSize: .large, contrast: .soft)
        self.preferences.paperSettings = PaperSettings(page: .ivory)
        let typography = TypographySettingsViewController(preferences: self.preferences, fontChooser: FontChooserStub())
        _ = typography.view
        #expect(typography.previewView.backgroundColor == PaperTone.ivory.page)
        #expect(typography.previewView.enclosingScrollView?.backgroundColor == PaperTone.ivory.page)
        typography.settingChanged(nil)
        #expect(self.preferences.typographySettings == TypographySettings(textSize: .large, contrast: .soft))
        typography.restoreDefaults(nil)
        #expect(self.preferences.typographySettings == TypographySettings(contrast: .soft))
        #expect(typography.restoreDefaultsButton.isEnabled == false)
        #expect(typography.presetPopUp.titleOfSelectedItem == "Standard")
        let source = SourceSettingsViewController(preferences: self.preferences)
        _ = source.view
        #expect(source.restoreDefaultsButton.isEnabled == false)
        #expect(source.previewView.backgroundColor == PaperTone.ivory.page)
        source.restoreDefaults(nil)
        #expect(self.preferences.sourceSettings.contrast == .soft)
    }

    /// The brightness of blue in the picture's title bar, sidebar, and page.
    func brightness(_ paper: PaperSettings) throws -> [CGFloat] {
        let preview = PaperPreviewView(size: NSSize(width: 460, height: 340))
        preview.paper = paper
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 460, pixelsHigh: 340, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        preview.cacheDisplay(in: preview.bounds, to: bitmap)
        return [(300, 8), (50, 300), (430, 320)].map { bitmap.colorAt(x: $0.0, y: $0.1)?.usingColorSpace(.sRGB)?.blueComponent ?? -1 }
    }

    /// Each area of the picture has its tone.
    @Test func thePreviewShowsTheWindow() throws {
        let mixed = try self.brightness(PaperSettings(isWholeWindow: false, page: .ivory, titleBar: .gray, sidebar: .sepia))
        #expect(mixed[0] > mixed[1])
        #expect(mixed[2] > mixed[0])
        // The system's sidebar is darker than the page and the title bar.
        let white = try self.brightness(PaperSettings())
        #expect(white[0] > white[1])
        #expect(white[2] > white[0])
        #expect(white[1] > mixed[1])
    }
}
