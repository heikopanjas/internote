import AppKit

/// The popup for a note's properties: its sharing, which can be changed here, its dates, its file, and its size. The New Note panel has
/// one for its draft, which has neither a file nor dates.
@MainActor
internal final class PropertiesController: NSObject, WindowPopup {
    internal static let width: CGFloat = 480
    private static let margin: CGFloat = 28
    /// Between two properties, and between the parts of one.
    private static let rowSpacing: CGFloat = 16
    private static let innerSpacing: CGFloat = 8
    /// The row of the button below the file.
    private static let revealRow = 4
    /// Stands for a value that isn't known.
    private static let unknown = "–"

    internal let panel: PropertiesPanel
    internal let sharingButton = SharingPopUpButton()
    internal let createdLabel = PropertiesController.valueLabel()
    internal let modifiedLabel = PropertiesController.valueLabel()
    internal let pathLabel = PropertiesController.valueLabel()
    internal let revealButton = NSButton(title: String(localized: "Show in Finder"), target: nil, action: nil)
    internal let sizeLabel = PropertiesController.valueLabel()
    /// Shows instead of the properties when there is no note.
    internal let emptyLabel = NSTextField(labelWithString: String(localized: "No Note Selected"))
    /// The note behind the popup, or nil without one.
    internal var properties: () -> NoteProperties? = { nil }
    /// Gives the note another sharing, or takes its own away for nil.
    internal var onSetSharing: (NoteSharing?) -> Void = { _ in }
    /// Called with a note's file to show in the Finder.
    internal var onReveal: (URL) -> Void = { _ in }
    /// The font of everything, asked for each time the properties load.
    internal var font: () -> NSFont = { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
    /// Called when the popup opened or closed.
    internal var onVisibilityChange: (Bool) -> Void = { _ in }
    internal var sharingDisplay = SharingDisplay() {
        didSet {
            self.sharingButton.standard = self.sharingDisplay.standard
        }
    }
    internal private(set) var loadTask: Task<Void, Never>?
    private var loadCount = 0
    private var file: NoteProperties.File?
    private let grid: NSGridView

    internal init(isFloating: Bool = false) {
        self.panel = PropertiesPanel(title: String(localized: "Properties"), width: Self.width, contentHeight: 60, isFloating: isFloating)
        self.grid = NSGridView(views: [
            [Self.nameLabel(String(localized: "Sharing:")), self.sharingButton],
            [Self.nameLabel(String(localized: "Created:")), self.createdLabel],
            [Self.nameLabel(String(localized: "Modified:")), self.modifiedLabel],
            [Self.nameLabel(String(localized: "File:")), self.pathLabel],
            [NSGridCell.emptyContentView, self.revealButton],
            [Self.nameLabel(String(localized: "Size:")), self.sizeLabel]
        ])
        super.init()
        self.panel.onClose = { [weak self] in
            self?.close()
        }
        self.panel.onSetSharing = { [weak self] sharing in
            self?.set(sharing: sharing)
        }
        self.sharingButton.onChoose = { [weak self] sharing in
            self?.set(sharing: sharing)
        }
        self.revealButton.target = self
        self.revealButton.action = #selector(self.reveal(_:))
        self.layOut()
    }

    private static func nameLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.textColor = .secondaryLabelColor
        return label
    }

    private static func valueLabel() -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.isSelectable = true
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    private func layOut() -> Void {
        self.emptyLabel.textColor = .secondaryLabelColor
        self.grid.column(at: 0).xPlacement = .trailing
        self.grid.rowSpacing = Self.innerSpacing
        self.grid.columnSpacing = 16
        self.grid.rowAlignment = .firstBaseline
        self.grid.setContentHuggingPriority(.required, for: .vertical)
        let content = self.panel.content
        for view in [self.grid, self.emptyLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            self.grid.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.margin),
            self.grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.margin),
            self.grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.margin),
            self.emptyLabel.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            self.emptyLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.margin)
        ])
    }

    // MARK: - Opening and closing

    internal func show(over window: NSWindow, under anchor: NSView) -> Void {
        self.panel.show(over: window, under: anchor)
        self.reload()
        self.onVisibilityChange(true)
    }

    internal func close() -> Void {
        guard self.isShown == true else {
            return
        }
        self.panel.dismiss()
        self.onVisibilityChange(false)
    }

    /// Gives everything the font, and the controls the size that goes with it.
    private func applyFont() -> Void {
        let font = self.font()
        let names = (0 ..< self.grid.numberOfRows).compactMap { self.grid.cell(atColumnIndex: 0, rowIndex: $0).contentView as? NSTextField }
        for label in names + [self.createdLabel, self.modifiedLabel, self.pathLabel, self.sizeLabel, self.emptyLabel] {
            label.font = font
        }
        let controlSizes: [NSControl.ControlSize] = [.small, .regular, .large]
        let controlSize = controlSizes.first { NSFont.systemFontSize(for: $0) >= font.pointSize } ?? .large
        for button in [self.sharingButton, self.revealButton] {
            button.controlSize = controlSize
            button.font = font
        }
        // As wide as the widest name also when its row is hidden, so the values stay in their place.
        self.grid.column(at: 0).width = names.map(\.fittingSize.width).reduce(0, max)
    }

    // MARK: - Values

    /// Shows the note as it is now, while the popup shows. The file's dates and the size follow, and only those of the latest note.
    internal func reload() -> Void {
        guard self.isShown == true else {
            return
        }
        self.loadCount += 1
        let number = self.loadCount
        let properties = self.properties()
        self.show(properties)
        guard let properties = properties else {
            return
        }
        self.loadTask = Task {
            async let size = TextLength.measured(properties.text)
            var dates: NoteFileDates?
            if let file = properties.file {
                dates = await NoteFiles.dates(of: file.url)
            }
            let text = Self.text(for: await size)
            if number == self.loadCount {
                self.createdLabel.stringValue = Self.text(for: properties.created ?? dates?.created)
                self.modifiedLabel.stringValue = Self.text(for: dates?.modified)
                self.sizeLabel.stringValue = text
            }
        }
    }

    /// What is known at once. Another note's dates and size don't stay until its own are there.
    private func show(_ properties: NoteProperties?) -> Void {
        self.applyFont()
        let file = properties?.file
        if file != self.file || properties == nil {
            for label in [self.createdLabel, self.modifiedLabel, self.sizeLabel] {
                label.stringValue = Self.unknown
            }
        }
        self.file = file
        self.panel.sharing = properties?.sharing
        self.panel.canSetSharing = properties?.canSetSharing == true
        self.sharingButton.own = properties?.sharing
        self.sharingButton.isEnabled = self.panel.canSetSharing
        self.pathLabel.stringValue = file?.path ?? ""
        self.pathLabel.toolTip = file?.path
        self.showRows(hasFile: file != nil)
        self.grid.isHidden = properties == nil
        self.emptyLabel.isHidden = properties != nil
        let shown: NSView = properties == nil ? self.emptyLabel : self.grid
        self.panel.contentHeight = shown.fittingSize.height.rounded(.up) + 2 * Self.margin
    }

    /// Hides the rows without a value, and the sharing if the settings say so. Every row but the first has the space of a property above it.
    private func showRows(hasFile: Bool) -> Void {
        self.grid.row(at: 0).isHidden = self.sharingDisplay.places.contains(.popup) == false
        for row in 1 ... Self.revealRow {
            self.grid.row(at: row).isHidden = hasFile == false
        }
        let shown = (0 ..< self.grid.numberOfRows).map { self.grid.row(at: $0) }.filter { $0.isHidden == false }
        for row in shown {
            let isFirst = row === shown.first || row === self.grid.row(at: Self.revealRow)
            row.topPadding = isFirst == true ? 0 : Self.rowSpacing - Self.innerSpacing
        }
    }

    private static func text(for date: Date?) -> String {
        return date.map { $0.formatted(date: .long, time: .shortened) } ?? Self.unknown
    }

    private static func text(for size: TextLength) -> String {
        let words = size.words == 1 ? String(localized: "1 word") : String(localized: "\(size.words.formatted()) words")
        let characters = size.characters == 1 ? String(localized: "1 character") : String(localized: "\(size.characters.formatted()) characters")
        return "\(words), \(characters)"
    }

    // MARK: - Actions

    /// Shows afterwards what the note has, since it may refuse the change.
    private func set(sharing: NoteSharing?) -> Void {
        self.onSetSharing(sharing)
        self.reload()
    }

    @objc internal func reveal(_ sender: Any?) -> Void {
        if let file = self.file {
            self.onReveal(file.url)
        }
    }
}
