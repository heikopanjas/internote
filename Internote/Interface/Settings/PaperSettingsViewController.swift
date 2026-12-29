import AppKit

/// The Paper tab: the tone of the paper, for the whole window or for its areas, and how dark the text on it is.
@MainActor
internal final class PaperSettingsViewController: NSViewController, SettingsPane {
    private static let popUpWidth: CGFloat = 170
    private static let previewSize = NSSize(width: 460, height: 340)

    internal let areaPopUp = NSPopUpButton()
    /// The page's tone, which is the whole window's too.
    internal let pagePopUp = NSPopUpButton()
    internal let titleBarPopUp = NSPopUpButton()
    internal let sidebarPopUp = NSPopUpButton()
    internal let contrastPopUp = NSPopUpButton()
    internal let pageLabel = SettingsLayout.label("")
    internal let preview = PaperPreviewView(size: PaperSettingsViewController.previewSize)
    /// Called after a change was stored.
    internal var onChange: () -> Void = {}

    private let preferences: Preferences
    private var grid: NSGridView?

    internal init(preferences: Preferences) {
        self.preferences = preferences
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "Paper")
    }

    internal var paneSymbolName: String {
        return "doc.plaintext"
    }

    override internal func loadView() {
        self.areaPopUp.addItems(withTitles: [String(localized: "The Whole Window"), String(localized: "Single Areas")])
        for popUp in [self.pagePopUp, self.titleBarPopUp, self.sidebarPopUp] {
            popUp.addItems(withTitles: PaperTone.allCases.map(\.displayName))
            for (item, tone) in zip(popUp.itemArray, PaperTone.allCases) {
                item.image = Self.swatch(tone)
            }
        }
        self.contrastPopUp.addItems(withTitles: TextContrast.allCases.map(\.displayName))
        for popUp in [self.areaPopUp, self.pagePopUp, self.titleBarPopUp, self.sidebarPopUp, self.contrastPopUp] {
            popUp.target = self
            popUp.action = #selector(self.settingChanged(_:))
            popUp.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
        }
        let grid = SettingsLayout.grid([
            [SettingsLayout.label(String(localized: "Apply To:")), self.areaPopUp],
            [self.pageLabel, self.pagePopUp],
            [SettingsLayout.label(String(localized: "Title Bar:")), self.titleBarPopUp],
            [SettingsLayout.label(String(localized: "Sidebar:")), self.sidebarPopUp],
            [SettingsLayout.label(String(localized: "Text Contrast:")), self.contrastPopUp]
        ])
        grid.column(at: 0).width = 120
        grid.column(at: 1).width = Self.popUpWidth
        SettingsLayout.startGroup(at: 4, in: grid)
        self.grid = grid
        let columns = NSStackView(views: [grid, self.preview])
        columns.alignment = .top
        columns.spacing = 20
        self.view = SettingsLayout.container(for: columns, isCentered: true)
        self.refresh()
    }

    /// The tone as a small circle.
    private static func swatch(_ tone: PaperTone) -> NSImage {
        return NSImage(size: NSSize(width: 14, height: 14), flipped: false) { bounds in
            let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            tone.page.setFill()
            circle.fill()
            NSColor.tertiaryLabelColor.setStroke()
            circle.stroke()
            return true
        }
    }

    internal func refresh() -> Void {
        if self.isViewLoaded == false {
            return
        }
        let paper = self.preferences.paperSettings
        let settings = self.preferences.typographySettings
        self.areaPopUp.selectItem(at: paper.isWholeWindow == true ? 0 : 1)
        for (popUp, tone) in [(self.pagePopUp, paper.page), (self.titleBarPopUp, paper.titleBar), (self.sidebarPopUp, paper.sidebar)] {
            popUp.selectItem(withTitle: tone.displayName)
        }
        self.contrastPopUp.selectItem(withTitle: settings.contrast.displayName)
        self.pageLabel.stringValue = paper.isWholeWindow == true ? String(localized: "Tone:") : String(localized: "Page:")
        for popUp in [self.titleBarPopUp, self.sidebarPopUp] {
            self.grid?.cell(for: popUp)?.row?.isHidden = paper.isWholeWindow
        }
        self.preview.paper = paper
        self.preview.textView.textStorage?.setAttributedString(TypographySettingsViewController.preview(settings))
    }

    @objc internal func settingChanged(_ sender: Any?) -> Void {
        let tones = [self.pagePopUp, self.titleBarPopUp, self.sidebarPopUp].map { PaperTone.allCases[$0.indexOfSelectedItem] }
        self.preferences.paperSettings = PaperSettings(isWholeWindow: self.areaPopUp.indexOfSelectedItem == 0, page: tones[0], titleBar: tones[1], sidebar: tones[2])
        self.preferences.typographySettings.contrast = TextContrast.allCases[self.contrastPopUp.indexOfSelectedItem]
        self.refresh()
        self.onChange()
    }
}
