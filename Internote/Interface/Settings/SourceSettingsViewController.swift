import AppKit

/// The Source tab: the monospaced font, size, and spacings of a note's source, which ⌘. shows, with a preview of a sample
/// note's whole file. Every change is saved right away and restyles open notes that show their source.
@MainActor
internal final class SourceSettingsViewController: NSViewController, SettingsPane {
    /// The sample note's whole file, header included.
    internal static let sampleSource = """
        :PROPERTIES:
        :ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
        :CREATED:  [2026-12-20 Sun 15:27]
        :END:
        #+TITLE: Wochenendeinkauf
        #+CATEGORY: Haushalt
        #+FILETAGS: :einkauf:

        * Liste [1/3]
        - [ ] Milch
        - [X] Brot
        - [ ] Kartoffeln, 2 kg

        """

    internal let fontPopUp = NSPopUpButton()
    internal let textSizePopUp = NSPopUpButton()
    internal let lineSpacingPopUp = NSPopUpButton()
    internal let paragraphSpacingPopUp = NSPopUpButton()
    internal let characterSpacingPopUp = NSPopUpButton()
    /// The menus are a little wider than the Typography tab's: each family shows its name in itself, and monospaced names
    /// run long. Labels, menus, and the preview together fill the fixed pane width (`SettingsLayout.paneWidth`).
    internal static let fontPopUpWidth: CGFloat = 185
    internal let restoreDefaultsButton = NSButton(title: String(localized: "Restore Defaults"), target: nil, action: nil)
    internal let previewView = NSTextView(usingTextLayoutManager: true)
    /// Called after a change, so open notes take the new look.
    internal var onChange: () -> Void = {}
    /// The families the font menu offers.
    internal let families: [String]

    private let preferences: Preferences

    internal init(preferences: Preferences, families: [String] = SourceSettings.monospacedFamilies()) {
        self.preferences = preferences
        self.families = families
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "Source")
    }

    internal var paneSymbolName: String {
        return "chevron.left.forwardslash.chevron.right"
    }

    override internal func loadView() {
        // Each family shows its name in itself; SF Mono goes by its own name.
        for family in self.families {
            self.fontPopUp.addItem(withTitle: family)
            let name = family == SourceSettings.systemMono ? "SF Mono" : family
            let sample = NotesFontProvider.shared.font(family: family, size: NSFont.systemFontSize)
            self.fontPopUp.lastItem?.attributedTitle = NSAttributedString(string: name, attributes: [.font: sample])
        }
        self.textSizePopUp.addItems(withTitles: TextSize.allCases.map(\.displayName))
        self.lineSpacingPopUp.addItems(withTitles: LineSpacing.allCases.map(\.displayName))
        self.paragraphSpacingPopUp.addItems(withTitles: ParagraphSpacingLevel.allCases.map(\.displayName))
        self.characterSpacingPopUp.addItems(withTitles: CharacterSpacing.allCases.map(\.displayName))
        for popUp in self.popUps {
            popUp.target = self
            popUp.action = #selector(self.settingChanged(_:))
            popUp.widthAnchor.constraint(equalToConstant: Self.fontPopUpWidth).isActive = true
        }
        self.restoreDefaultsButton.target = self
        self.restoreDefaultsButton.action = #selector(self.restoreDefaults(_:))
        let grid = SettingsLayout.grid([
            [SettingsLayout.label(String(localized: "Source Font:")), self.fontPopUp],
            [SettingsLayout.label(String(localized: "Text Size:")), self.textSizePopUp],
            [SettingsLayout.label(String(localized: "Line Spacing:")), self.lineSpacingPopUp],
            [SettingsLayout.label(String(localized: "Paragraph Spacing:")), self.paragraphSpacingPopUp],
            [SettingsLayout.label(String(localized: "Character Spacing:")), self.characterSpacingPopUp],
            [NSGridCell.emptyContentView, self.restoreDefaultsButton]
        ])
        grid.column(at: 1).width = Self.fontPopUpWidth
        // The labels keep their full width; the preview beside the grid has a fixed width instead.
        grid.setContentCompressionResistancePriority(.required, for: .horizontal)
        for row in 0 ..< grid.numberOfRows {
            grid.cell(atColumnIndex: 0, rowIndex: row).contentView?.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        for groupStart in [2, 5] {
            SettingsLayout.startGroup(at: groupStart, in: grid)
        }
        let previewScroll = NSScrollView()
        previewScroll.documentView = self.previewView
        previewScroll.hasVerticalScroller = true
        // Source lines don't wrap; long ones scroll sideways, as in the editor's source view.
        previewScroll.hasHorizontalScroller = true
        self.previewView.isHorizontallyResizable = true
        self.previewView.textContainer?.widthTracksTextView = false
        self.previewView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        previewScroll.borderType = .lineBorder
        previewScroll.drawsBackground = true
        self.previewView.autoresizingMask = [.width]
        self.previewView.isEditable = false
        self.previewView.textContainerInset = SettingsLayout.previewInset
        previewScroll.setAccessibilityLabel(String(localized: "Preview"))
        NSLayoutConstraint.activate([
            previewScroll.widthAnchor.constraint(equalToConstant: SettingsLayout.previewSize.width),
            previewScroll.heightAnchor.constraint(equalToConstant: SettingsLayout.previewSize.height)
        ])
        let columns = NSStackView(views: [grid, previewScroll])
        columns.alignment = .top
        columns.spacing = 20
        self.view = SettingsLayout.container(for: columns)
        self.refresh()
    }

    internal func refresh() -> Void {
        if self.isViewLoaded == false {
            return
        }
        let settings = self.preferences.sourceSettings
        self.fontPopUp.selectItem(at: Self.index(of: settings.fontFamily, in: self.families))
        self.textSizePopUp.selectItem(at: Self.index(of: settings.textSize, in: TextSize.allCases))
        self.lineSpacingPopUp.selectItem(at: Self.index(of: settings.lineSpacing, in: LineSpacing.allCases))
        self.paragraphSpacingPopUp.selectItem(at: Self.index(of: settings.paragraphSpacing, in: ParagraphSpacingLevel.allCases))
        self.characterSpacingPopUp.selectItem(at: Self.index(of: settings.characterSpacing, in: CharacterSpacing.allCases))
        var standard = SourceSettings.standard(families: self.families)
        standard.contrast = settings.contrast
        self.restoreDefaultsButton.isEnabled = settings != standard
        SettingsLayout.show(self.preferences.paperSettings.page, behind: self.previewView)
        let preview = NSMutableAttributedString(string: Self.sampleSource)
        settings.style(preview, in: NSRange(location: 0, length: preview.length))
        self.previewView.textStorage?.setAttributedString(preview)
    }

    /// Saves what the menus show; a menu without a selection keeps the saved choice.
    @objc internal func settingChanged(_ sender: Any?) -> Void {
        var settings = self.preferences.sourceSettings
        if self.families.indices.contains(self.fontPopUp.indexOfSelectedItem) == true {
            settings.fontFamily = self.families[self.fontPopUp.indexOfSelectedItem]
        }
        settings.textSize = Self.choice(in: self.textSizePopUp, saved: settings.textSize)
        settings.lineSpacing = Self.choice(in: self.lineSpacingPopUp, saved: settings.lineSpacing)
        settings.paragraphSpacing = Self.choice(in: self.paragraphSpacingPopUp, saved: settings.paragraphSpacing)
        settings.characterSpacing = Self.choice(in: self.characterSpacingPopUp, saved: settings.characterSpacing)
        self.save(settings)
    }

    /// The menus in the order of the grid.
    internal var popUps: [NSPopUpButton] {
        return [self.fontPopUp, self.textSizePopUp, self.lineSpacingPopUp, self.paragraphSpacingPopUp, self.characterSpacingPopUp]
    }

    /// The choice a menu shows, or the saved one when it shows none.
    private static func choice<Choice: TypographyChoice>(in popUp: NSPopUpButton, saved: Choice) -> Choice {
        let choices = Choice.allCases
        return choices.indices.contains(popUp.indexOfSelectedItem) == true ? choices[popUp.indexOfSelectedItem] : saved
    }

    /// The item to select for a value; none (-1) for a saved family that is no longer installed.
    private static func index<Value: Equatable>(of value: Value, in values: [Value]) -> Int {
        for (index, candidate) in values.enumerated() where candidate == value {
            return index
        }
        return -1
    }

    @objc internal func restoreDefaults(_ sender: Any?) -> Void {
        self.save(SourceSettings.standard(families: self.families))
    }

    private func save(_ settings: SourceSettings) -> Void {
        self.preferences.sourceSettings = settings
        self.refresh()
        self.onChange()
    }
}
