import AppKit
import Foundation
import IntertextCore
import IntertextPresentation
import IntertextText

/// A Typography setting with a name for its menu.
internal protocol TypographyChoice: CaseIterable, Equatable where AllCases == [Self] {
    var displayName: String { get }
}

extension ReadingFont: TypographyChoice {}
extension TextSize: TypographyChoice {}
extension FigureStyle: TypographyChoice {}
extension LineSpacing: TypographyChoice {}
extension ParagraphSpacingLevel: TypographyChoice {}
extension CharacterSpacing: TypographyChoice {}
extension ReadingAlignment: TypographyChoice {}
extension BulletStyle: TypographyChoice {}
extension CheckboxStyle: TypographyChoice {}
extension CheckboxSize: TypographyChoice {}

/// The Typography tab: every font and spacing choice of notes, with a live preview of a sample note. Every change is saved right
/// away and restyles the open notes.
@MainActor
internal final class TypographySettingsViewController: NSViewController, SettingsPane {
    internal static let popUpWidth: CGFloat = 170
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

    internal let readingFontPopUp = NSPopUpButton()
    internal let textSizePopUp = NSPopUpButton()
    internal let figuresPopUp = NSPopUpButton()
    internal let lineSpacingPopUp = NSPopUpButton()
    internal let paragraphSpacingPopUp = NSPopUpButton()
    internal let characterSpacingPopUp = NSPopUpButton()
    internal let alignmentPopUp = NSPopUpButton()
    internal let bulletsPopUp = NSPopUpButton()
    internal let checkboxesPopUp = NSPopUpButton()
    internal let checkboxSizePopUp = NSPopUpButton()
    internal let hyphenationCheckbox = NSButton(
        checkboxWithTitle: String(localized: "Hyphenation"), target: nil, action: nil)
    internal let ligaturesCheckbox = NSButton(checkboxWithTitle: String(localized: "Ligatures"), target: nil, action: nil)
    internal let restoreDefaultsButton = NSButton(title: String(localized: "Restore Defaults"), target: nil, action: nil)
    internal let previewView = MarkupTextView(frame: .zero)
    /// Called after a change, so open notes take the new typography.
    internal var onChange: () -> Void = {}

    private let preferences: Preferences

    internal init(preferences: Preferences) {
        self.preferences = preferences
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
        Self.fill(self.readingFontPopUp, with: ReadingFont.self)
        Self.fill(self.textSizePopUp, with: TextSize.self)
        Self.fill(self.figuresPopUp, with: FigureStyle.self)
        Self.fill(self.lineSpacingPopUp, with: LineSpacing.self)
        Self.fill(self.paragraphSpacingPopUp, with: ParagraphSpacingLevel.self)
        Self.fill(self.characterSpacingPopUp, with: CharacterSpacing.self)
        Self.fill(self.alignmentPopUp, with: ReadingAlignment.self)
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
            [SettingsLayout.label(String(localized: "Reading Font:")), self.readingFontPopUp],
            [SettingsLayout.label(String(localized: "Text Size:")), self.textSizePopUp],
            [SettingsLayout.label(String(localized: "Figures:")), self.figuresPopUp],
            [SettingsLayout.label(String(localized: "Line Spacing:")), self.lineSpacingPopUp],
            [SettingsLayout.label(String(localized: "Paragraph Spacing:")), self.paragraphSpacingPopUp],
            [SettingsLayout.label(String(localized: "Character Spacing:")), self.characterSpacingPopUp],
            [SettingsLayout.label(String(localized: "Alignment:")), self.alignmentPopUp],
            [SettingsLayout.label(String(localized: "List Bullets:")), self.bulletsPopUp],
            [SettingsLayout.label(String(localized: "Checkboxes:")), self.checkboxesPopUp],
            [SettingsLayout.label(String(localized: "Checkbox Size:")), self.checkboxSizePopUp],
            [NSGridCell.emptyContentView, self.hyphenationCheckbox],
            [NSGridCell.emptyContentView, self.ligaturesCheckbox],
            [NSGridCell.emptyContentView, self.restoreDefaultsButton]
        ])
        grid.column(at: 1).width = Self.popUpWidth
        // The labels keep their full width; the preview beside the grid has a fixed width instead.
        grid.setContentCompressionResistancePriority(.required, for: .horizontal)
        for row in 0 ..< grid.numberOfRows {
            grid.cell(atColumnIndex: 0, rowIndex: row).contentView?.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        for groupStart in [3, 6, 7, 10, 12] {
            SettingsLayout.startGroup(at: groupStart, in: grid)
        }

        let previewScroll = NSScrollView()
        previewScroll.documentView = self.previewView
        previewScroll.hasVerticalScroller = true
        previewScroll.borderType = .lineBorder
        previewScroll.drawsBackground = true
        previewScroll.backgroundColor = .textBackgroundColor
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

    /// The menus in the order of the grid.
    internal var popUps: [NSPopUpButton] {
        return [
            self.readingFontPopUp, self.textSizePopUp, self.figuresPopUp, self.lineSpacingPopUp,
            self.paragraphSpacingPopUp, self.characterSpacingPopUp, self.alignmentPopUp,
            self.bulletsPopUp, self.checkboxesPopUp, self.checkboxSizePopUp
        ]
    }

    internal func refresh() -> Void {
        if self.isViewLoaded == false {
            return
        }
        let settings = self.preferences.typographySettings
        Self.select(settings.readingFont, in: self.readingFontPopUp)
        Self.select(settings.textSize, in: self.textSizePopUp)
        Self.select(settings.figures, in: self.figuresPopUp)
        Self.select(settings.lineSpacing, in: self.lineSpacingPopUp)
        Self.select(settings.paragraphSpacing, in: self.paragraphSpacingPopUp)
        Self.select(settings.characterSpacing, in: self.characterSpacingPopUp)
        Self.select(settings.alignment, in: self.alignmentPopUp)
        Self.select(settings.bullets, in: self.bulletsPopUp)
        Self.select(settings.checkboxes, in: self.checkboxesPopUp)
        Self.select(settings.checkboxSize, in: self.checkboxSizePopUp)
        // Checkboxes as typed are as large as the text.
        self.checkboxSizePopUp.isEnabled = settings.checkboxes != .asTyped
        self.hyphenationCheckbox.state = (settings.hyphenation == true) ? .on : .off
        self.ligaturesCheckbox.state = (settings.ligatures == true) ? .on : .off
        self.restoreDefaultsButton.isEnabled = settings != .standard
        self.previewView.textStorage?.setAttributedString(Self.preview(settings))
    }

    /// Saves what the controls show. A menu without a selection keeps its saved choice.
    @objc internal func settingChanged(_ sender: Any?) -> Void {
        let saved = self.preferences.typographySettings
        var settings = TypographySettings()
        settings.readingFont = Self.choice(in: self.readingFontPopUp, saved: saved.readingFont)
        settings.textSize = Self.choice(in: self.textSizePopUp, saved: saved.textSize)
        settings.figures = Self.choice(in: self.figuresPopUp, saved: saved.figures)
        settings.lineSpacing = Self.choice(in: self.lineSpacingPopUp, saved: saved.lineSpacing)
        settings.paragraphSpacing = Self.choice(in: self.paragraphSpacingPopUp, saved: saved.paragraphSpacing)
        settings.characterSpacing = Self.choice(in: self.characterSpacingPopUp, saved: saved.characterSpacing)
        settings.alignment = Self.choice(in: self.alignmentPopUp, saved: saved.alignment)
        settings.bullets = Self.choice(in: self.bulletsPopUp, saved: saved.bullets)
        settings.checkboxes = Self.choice(in: self.checkboxesPopUp, saved: saved.checkboxes)
        settings.checkboxSize = Self.choice(in: self.checkboxSizePopUp, saved: saved.checkboxSize)
        settings.hyphenation = self.hyphenationCheckbox.state == .on
        settings.ligatures = self.ligaturesCheckbox.state == .on
        self.save(settings)
    }

    @objc internal func restoreDefaults(_ sender: Any?) -> Void {
        self.save(.standard)
    }

    /// The sample note as the editor shows it with these settings.
    internal static func preview(_ settings: TypographySettings) -> NSAttributedString {
        return NoteStyler(settings: settings, language: "de").styled(Self.sampleNote)
    }

    private func save(_ settings: TypographySettings) -> Void {
        self.preferences.typographySettings = settings
        self.refresh()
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
