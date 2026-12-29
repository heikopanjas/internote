import AppKit
import Foundation
import IntertextCore
import IntertextPresentation
import IntertextText

/// A Typography setting with a name for its menu.
internal protocol TypographyChoice: CaseIterable, Equatable where AllCases == [Self] {
    var displayName: String { get }
}

extension TypographyPreset: TypographyChoice {}
extension ReadingFont: TypographyChoice {}
extension TextSize: TypographyChoice {}
extension FigureStyle: TypographyChoice {}
extension LineSpacing: TypographyChoice {}
extension ParagraphSpacingLevel: TypographyChoice {}
extension CharacterSpacing: TypographyChoice {}
extension ReadingAlignment: TypographyChoice {}
extension LineLength: TypographyChoice {}
extension BulletStyle: TypographyChoice {}
extension CheckboxStyle: TypographyChoice {}
extension CheckboxSize: TypographyChoice {}

/// The Typography tab: complete looks to pick from, and every font and spacing choice of notes, with a live preview of a sample note. Every change is saved right
/// away and restyles the open notes.
@MainActor
internal final class TypographySettingsViewController: NSViewController, SettingsPane {
    internal static let popUpWidth: CGFloat = 170
    /// Room for the slider below a menu, with its value beside it.
    private static let controlWidth: CGFloat = 200
    private static let sliderWidth: CGFloat = 104
    /// The note the preview shows: a heading with its counter and tag, a paragraph with figures and an italic word, a checklist, and
    /// a list with a nested one under a smaller heading.
    internal static let sampleNote = """
        * Wochenendeinkauf [1/3] :einkauf:
        Für Samstag, den 20. Dezember 2026, die /frische/ Liste mit 3 Dingen.

        - [ ] Milch
        - [X] Brot
        - [ ] Kartoffeln, 2 kg

        ** Nicht vergessen
        - Pfandflaschen
          - die aus dem Keller
          - die vom Balkon
        - Einkaufstasche

        """

    /// Its last item, Custom, only shows while the settings are none of the presets.
    internal let presetPopUp = NSPopUpButton()
    internal let readingFontPopUp = NSPopUpButton()
    internal let textSizePopUp = NSPopUpButton()
    internal let figuresPopUp = NSPopUpButton()
    internal let lineSpacingPopUp = NSPopUpButton()
    internal let paragraphSpacingPopUp = NSPopUpButton()
    internal let characterSpacingPopUp = NSPopUpButton()
    internal let alignmentPopUp = NSPopUpButton()
    internal let lineLengthPopUp = NSPopUpButton()
    internal let bulletsPopUp = NSPopUpButton()
    internal let checkboxesPopUp = NSPopUpButton()
    internal let checkboxSizePopUp = NSPopUpButton()
    internal let hyphenationCheckbox = NSButton(
        checkboxWithTitle: String(localized: "Hyphenation"), target: nil, action: nil)
    internal let ligaturesCheckbox = NSButton(checkboxWithTitle: String(localized: "Ligatures"), target: nil, action: nil)
    internal let restoreDefaultsButton = NSButton(title: String(localized: "Restore Defaults"), target: nil, action: nil)
    internal let lineLengthSlider = NSSlider()
    internal let lineLengthLabel = NSTextField(labelWithString: "")
    internal let previewView = MarkupTextView(frame: .zero)
    /// Called after a change, so open notes take the new typography.
    internal var onChange: () -> Void = {}

    private let preferences: Preferences
    private let fontChooser: any FontChoosing
    private let lineLengthRow = NSStackView()
    private var grid: NSGridView?
    internal init(preferences: Preferences, fontChooser: any FontChoosing) {
        self.preferences = preferences
        self.fontChooser = fontChooser
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "Typography")
    }

    internal var paneSymbolName: String {
        return "textformat"
    }

    override internal func loadView() {
        Self.fill(self.presetPopUp, with: TypographyPreset.self)
        self.presetPopUp.addItem(withTitle: String(localized: "Custom"))
        self.presetPopUp.autoenablesItems = false
        self.presetPopUp.lastItem?.isEnabled = false
        self.presetPopUp.target = self
        self.presetPopUp.action = #selector(self.presetChosen(_:))
        self.presetPopUp.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
        Self.fill(self.readingFontPopUp, with: ReadingFont.self)
        Self.fill(self.textSizePopUp, with: TextSize.self)
        Self.fill(self.figuresPopUp, with: FigureStyle.self)
        Self.fill(self.lineSpacingPopUp, with: LineSpacing.self)
        Self.fill(self.paragraphSpacingPopUp, with: ParagraphSpacingLevel.self)
        Self.fill(self.characterSpacingPopUp, with: CharacterSpacing.self)
        Self.fill(self.alignmentPopUp, with: ReadingAlignment.self)
        Self.fill(self.lineLengthPopUp, with: LineLength.self)
        Self.fill(self.bulletsPopUp, with: BulletStyle.self)
        Self.fill(self.checkboxesPopUp, with: CheckboxStyle.self)
        Self.fill(self.checkboxSizePopUp, with: CheckboxSize.self)
        for (item, style) in zip(self.checkboxesPopUp.itemArray, CheckboxStyle.allCases) {
            item.image = style.symbolName.flatMap { ListMarker.image(shape: $0, mark: ListMarker.mark(.checked), size: NSFont.systemFontSize) }
        }
        // Each typeface shows its name in itself.
        for (item, font) in zip(self.readingFontPopUp.itemArray, ReadingFont.allCases) {
            let sample = NotesFontProvider.shared.font(family: font.themeFamily, size: NSFont.systemFontSize)
            item.attributedTitle = NSAttributedString(string: font.displayName, attributes: [.font: sample])
        }
        for popUp in [self.readingFontPopUp, self.textSizePopUp, self.lineSpacingPopUp, self.paragraphSpacingPopUp, self.characterSpacingPopUp, self.lineLengthPopUp] {
            popUp.menu?.addItem(.separator())
            popUp.addItem(withTitle: String(localized: "Custom…"))
        }
        // Its value is set right here, without a window.
        self.lineLengthPopUp.lastItem?.title = String(localized: "Custom")
        self.lineLengthSlider.minValue = Double(TypographySettings.lineLengths.lowerBound)
        self.lineLengthSlider.maxValue = Double(TypographySettings.lineLengths.upperBound)
        self.lineLengthSlider.controlSize = .small
        self.lineLengthSlider.target = self
        self.lineLengthSlider.action = #selector(self.lineLengthChanged(_:))
        self.lineLengthSlider.setAccessibilityLabel(String(localized: "Characters per Line"))
        self.lineLengthSlider.widthAnchor.constraint(equalToConstant: Self.sliderWidth).isActive = true
        self.lineLengthLabel.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        self.lineLengthLabel.textColor = .secondaryLabelColor
        self.lineLengthRow.setViews([self.lineLengthSlider, self.lineLengthLabel], in: .leading)
        for popUp in self.popUps {
            popUp.target = self
            popUp.action = #selector(self.settingChanged(_:))
            popUp.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
        }
        for checkbox in [self.hyphenationCheckbox, self.ligaturesCheckbox] {
            checkbox.target = self
            checkbox.action = #selector(self.settingChanged(_:))
        }
        self.restoreDefaultsButton.target = self
        self.restoreDefaultsButton.action = #selector(self.restoreDefaults(_:))

        let grid = SettingsLayout.grid([
            [SettingsLayout.label(String(localized: "Preset:")), self.presetPopUp],
            [SettingsLayout.label(String(localized: "Reading Font:")), self.readingFontPopUp],
            [SettingsLayout.label(String(localized: "Text Size:")), self.textSizePopUp],
            [SettingsLayout.label(String(localized: "Figures:")), self.figuresPopUp],
            [SettingsLayout.label(String(localized: "Line Spacing:")), self.lineSpacingPopUp],
            [SettingsLayout.label(String(localized: "Paragraph Spacing:")), self.paragraphSpacingPopUp],
            [SettingsLayout.label(String(localized: "Character Spacing:")), self.characterSpacingPopUp],
            [SettingsLayout.label(String(localized: "Alignment:")), self.alignmentPopUp],
            [SettingsLayout.label(String(localized: "Line Length:")), self.lineLengthPopUp],
            [NSGridCell.emptyContentView, self.lineLengthRow],
            [SettingsLayout.label(String(localized: "List Bullets:")), self.bulletsPopUp],
            [SettingsLayout.label(String(localized: "Checkboxes:")), self.checkboxesPopUp],
            [SettingsLayout.label(String(localized: "Checkbox Size:")), self.checkboxSizePopUp],
            [NSGridCell.emptyContentView, self.hyphenationCheckbox],
            [NSGridCell.emptyContentView, self.ligaturesCheckbox],
            [NSGridCell.emptyContentView, self.restoreDefaultsButton]
        ])
        grid.column(at: 1).width = Self.controlWidth
        self.grid = grid
        // The labels keep their full width; the preview beside the grid has a fixed width instead.
        grid.setContentCompressionResistancePriority(.required, for: .horizontal)
        for row in 0 ..< grid.numberOfRows {
            grid.cell(atColumnIndex: 0, rowIndex: row).contentView?.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        for groupStart in [1, 4, 7, 10, 13, 15] {
            SettingsLayout.startGroup(at: groupStart, in: grid)
        }

        let previewScroll = NSScrollView()
        previewScroll.documentView = self.previewView
        previewScroll.hasVerticalScroller = true
        previewScroll.borderType = .lineBorder
        previewScroll.drawsBackground = true
        self.previewView.autoresizingMask = [.width]
        self.previewView.isEditable = false
        self.previewView.margins = SettingsLayout.previewInset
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

    /// The Fonts window belongs to this tab.
    override internal func viewWillDisappear() {
        super.viewWillDisappear()
        self.fontChooser.close()
    }

    /// The menus of single choices, in the order of the grid.
    internal var popUps: [NSPopUpButton] {
        return [
            self.readingFontPopUp, self.textSizePopUp, self.figuresPopUp, self.lineSpacingPopUp,
            self.paragraphSpacingPopUp, self.characterSpacingPopUp, self.alignmentPopUp, self.lineLengthPopUp,
            self.bulletsPopUp, self.checkboxesPopUp, self.checkboxSizePopUp
        ]
    }

    internal func refresh() -> Void {
        if self.isViewLoaded == false {
            return
        }
        let settings = self.preferences.typographySettings
        self.showPreset(TypographyPreset.matching(settings))
        Self.select(settings.readingFont, in: self.readingFontPopUp)
        Self.select(settings.textSize, in: self.textSizePopUp)
        Self.select(settings.figures, in: self.figuresPopUp)
        Self.select(settings.lineSpacing, in: self.lineSpacingPopUp)
        Self.select(settings.paragraphSpacing, in: self.paragraphSpacingPopUp)
        Self.select(settings.characterSpacing, in: self.characterSpacingPopUp)
        Self.select(settings.alignment, in: self.alignmentPopUp)
        Self.select(settings.lineLength, in: self.lineLengthPopUp)
        self.showCustomValues(settings)
        self.showLineLength(settings)
        Self.select(settings.bullets, in: self.bulletsPopUp)
        Self.select(settings.checkboxes, in: self.checkboxesPopUp)
        Self.select(settings.checkboxSize, in: self.checkboxSizePopUp)
        // Checkboxes as typed are as large as the text.
        self.checkboxSizePopUp.isEnabled = settings.checkboxes != .asTyped
        self.hyphenationCheckbox.state = (settings.hyphenation == true) ? .on : .off
        self.ligaturesCheckbox.state = (settings.ligatures == true) ? .on : .off
        self.restoreDefaultsButton.isEnabled = settings != TypographySettings(contrast: settings.contrast)
        SettingsLayout.show(self.preferences.paperSettings.page, behind: self.previewView)
        self.previewView.textStorage?.setAttributedString(Self.preview(settings))
    }

    /// Saves what the controls show. A menu without a selection keeps its saved choice.
    ///
    /// Custom opens the Fonts window or the sheet for spacings, also when it is chosen already, and the setting changes only once something is
    /// picked there.
    @objc internal func settingChanged(_ sender: Any?) -> Void {
        if let popUp = sender as? NSPopUpButton, Self.isCustom(popUp) == true {
            if popUp === self.readingFontPopUp || popUp === self.textSizePopUp {
                self.refresh()
                self.chooseFont()
                return
            }
            if [self.lineSpacingPopUp, self.paragraphSpacingPopUp, self.characterSpacingPopUp].contains(popUp) == true {
                self.refresh()
                self.chooseSpacing()
                return
            }
        }
        let saved = self.preferences.typographySettings
        var settings = TypographySettings(contrast: saved.contrast)
        settings.readingFont = Self.choice(in: self.readingFontPopUp, saved: saved.readingFont)
        settings.textSize = Self.choice(in: self.textSizePopUp, saved: saved.textSize)
        settings.figures = Self.choice(in: self.figuresPopUp, saved: saved.figures)
        settings.lineSpacing = Self.choice(in: self.lineSpacingPopUp, saved: saved.lineSpacing)
        settings.paragraphSpacing = Self.choice(in: self.paragraphSpacingPopUp, saved: saved.paragraphSpacing)
        settings.characterSpacing = Self.choice(in: self.characterSpacingPopUp, saved: saved.characterSpacing)
        settings.alignment = Self.choice(in: self.alignmentPopUp, saved: saved.alignment)
        settings.lineLength = Self.choice(in: self.lineLengthPopUp, saved: saved.lineLength)
        settings.bullets = Self.choice(in: self.bulletsPopUp, saved: saved.bullets)
        settings.checkboxes = Self.choice(in: self.checkboxesPopUp, saved: saved.checkboxes)
        settings.checkboxSize = Self.choice(in: self.checkboxSizePopUp, saved: saved.checkboxSize)
        // A menu that shows Custom, or nothing, keeps what is saved.
        settings.customLineLength = Self.isPreset(self.lineLengthPopUp) == true ? nil : saved.customLineLength
        if Self.isCustom(self.lineLengthPopUp) == true {
            // The slider starts with the length in use, and at its end for the full width.
            settings.customLineLength = saved.charactersPerLine ?? TypographySettings.lineLengths.upperBound
        }
        settings.customFont = Self.isPreset(self.readingFontPopUp) == true ? nil : saved.customFont
        settings.customTextSize = Self.isPreset(self.textSizePopUp) == true ? nil : saved.customTextSize
        settings.customLineSpacing = Self.isPreset(self.lineSpacingPopUp) == true ? nil : saved.customLineSpacing
        settings.customParagraphSpacing = Self.isPreset(self.paragraphSpacingPopUp) == true ? nil : saved.customParagraphSpacing
        settings.customCharacterSpacing = Self.isPreset(self.characterSpacingPopUp) == true ? nil : saved.customCharacterSpacing
        settings.hyphenation = self.hyphenationCheckbox.state == .on
        settings.ligatures = self.ligaturesCheckbox.state == .on
        if sender as? NSPopUpButton === self.readingFontPopUp {
            self.fontChooser.close()
        }
        self.save(settings)
    }

    /// Takes a preset's whole look. The Fonts window would still show the font before.
    @objc internal func presetChosen(_ sender: Any?) -> Void {
        let saved = self.preferences.typographySettings
        for (index, preset) in TypographyPreset.allCases.enumerated() where index == self.presetPopUp.indexOfSelectedItem {
            self.fontChooser.close()
            self.save(preset.applied(to: saved))
        }
    }

    private func showPreset(_ preset: TypographyPreset?) -> Void {
        self.presetPopUp.lastItem?.isHidden = preset != nil
        if let preset = preset {
            Self.select(preset, in: self.presetPopUp)
        }
        else {
            self.presetPopUp.select(self.presetPopUp.lastItem)
        }
    }

    @objc internal func lineLengthChanged(_ sender: Any?) -> Void {
        var settings = self.preferences.typographySettings
        settings.customLineLength = self.lineLengthSlider.integerValue
        self.save(settings)
    }

    private static func isCustom(_ popUp: NSPopUpButton) -> Bool {
        return popUp.selectedItem != nil && popUp.selectedItem == popUp.lastItem
    }

    private static func isPreset(_ popUp: NSPopUpButton) -> Bool {
        return popUp.selectedItem != nil && Self.isCustom(popUp) == false
    }

    private func chooseFont() -> Void {
        self.fontChooser.show(Self.font(self.preferences.typographySettings)) { [weak self] font in
            self?.use(font)
        }
    }

    private func chooseSpacing() -> Void {
        self.presentAsSheet(
            SpacingSheetController(settings: self.preferences.typographySettings) { [weak self] settings in
                self?.save(settings)
            })
    }

    /// Takes the font picked in the Fonts window, and its size when that is another one. The spacings grow and shrink with the size.
    private func use(_ font: NSFont) -> Void {
        var settings = self.preferences.typographySettings
        let current = Self.font(settings)
        if font.fontName != current.fontName, let custom = CustomFont(name: font.fontName) {
            settings.customFont = custom
        }
        if font.pointSize != current.pointSize {
            settings.customTextSize = min(max(Double(font.pointSize), TypographySettings.textSizes.lowerBound), TypographySettings.textSizes.upperBound)
        }
        self.save(settings)
    }

    /// The font of ordinary text.
    private static func font(_ settings: TypographySettings) -> NSFont {
        let size = settings.pointSize
        return settings.customFont.flatMap { NSFont(name: $0.name, size: size) } ?? NotesFontProvider.shared.font(family: settings.fontFamily, size: size)
    }

    /// The last item of a menu names the custom value, the font in itself, and is selected while there is one.
    private func showCustomValues(_ settings: TypographySettings) -> Void {
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0 ... 2))
        let font = settings.customFont.map(\.family)
        Self.show(font, in: self.readingFontPopUp, font: font.map { NotesFontProvider.shared.font(family: $0, size: NSFont.systemFontSize) })
        Self.show(settings.customTextSize.map { String(localized: "\($0.formatted(number)) pt") }, in: self.textSizePopUp)
        Self.show(settings.customLineSpacing.map { "\($0.multiple.formatted(number))×" }, in: self.lineSpacingPopUp)
        Self.show(
            settings.customParagraphSpacing.map { String(localized: "\((($0.before + $0.after) * settings.pointSize).formatted(number)) pt") },
            in: self.paragraphSpacingPopUp)
        Self.show(settings.customCharacterSpacing.map { String(localized: "\(($0 * 100).formatted(number)) %") }, in: self.characterSpacingPopUp)
    }

    /// The slider shows below the menu while the line length is a custom one.
    private func showLineLength(_ settings: TypographySettings) -> Void {
        let length = settings.customLineLength
        if length != nil {
            self.lineLengthPopUp.select(self.lineLengthPopUp.lastItem)
        }
        self.lineLengthSlider.integerValue = length ?? 0
        self.lineLengthLabel.stringValue = String(localized: "\(length ?? 0) characters")
        self.grid?.cell(for: self.lineLengthRow)?.row?.isHidden = length == nil
    }

    private static func show(_ value: String?, in popUp: NSPopUpButton, font: NSFont? = nil) -> Void {
        guard let value = value else {
            popUp.lastItem?.attributedTitle = nil
            popUp.lastItem?.title = String(localized: "Custom…")
            return
        }
        let font = font ?? NSFont.menuFont(ofSize: NSFont.systemFontSize)
        popUp.lastItem?.attributedTitle = NSAttributedString(string: String(localized: "Custom: \(value)…"), attributes: [.font: font])
        popUp.select(popUp.lastItem)
    }

    @objc internal func restoreDefaults(_ sender: Any?) -> Void {
        self.save(TypographySettings(contrast: self.preferences.typographySettings.contrast))
    }

    /// The sample note as the editor shows it with these settings.
    internal static func preview(_ settings: TypographySettings) -> NSAttributedString {
        return NoteStyler(settings: settings, language: "de").styled(Self.sampleNote)
    }

    private func save(_ settings: TypographySettings) -> Void {
        self.preferences.typographySettings = settings
        self.refresh()
        self.fontChooser.follow(Self.font(settings))
        self.onChange()
    }

    private static func fill<Choice: TypographyChoice>(_ popUp: NSPopUpButton, with choice: Choice.Type) -> Void {
        popUp.removeAllItems()
        popUp.addItems(withTitles: Choice.allCases.map(\.displayName))
    }

    private static func select<Choice: TypographyChoice>(_ choice: Choice, in popUp: NSPopUpButton) -> Void {
        for (index, candidate) in Choice.allCases.enumerated() where candidate == choice {
            popUp.selectItem(at: index)
        }
    }

    private static func choice<Choice: TypographyChoice>(in popUp: NSPopUpButton, saved: Choice) -> Choice {
        let choices = Choice.allCases
        guard choices.indices.contains(popUp.indexOfSelectedItem) == true else {
            return saved
        }
        return choices[popUp.indexOfSelectedItem]
    }
}
