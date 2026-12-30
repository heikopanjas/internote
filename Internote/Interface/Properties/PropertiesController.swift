import AppKit

/// The popup for a note's properties: its sharing and its contexts and tags, which can be changed here, its dates, its file, and
/// its size. The New Note panel has one for its draft, which has neither a file nor dates.
@MainActor
internal final class PropertiesController: NSObject, ButtonPopup {
    internal static let width: CGFloat = 480
    private static let margin: CGFloat = 28
    private static let rowSpacing: CGFloat = 16
    private static let columnSpacing: CGFloat = 16
    /// Stands for a value that isn't known.
    private static let unknown = "–"

    internal let panel: PropertiesPanel
    internal let sharingButton = SharingPopUpButton()
    internal let mentionBar = MentionBarView(inset: 0, padding: 0, bottomPadding: 0)
    internal let createdLabel = PropertiesController.valueLabel()
    internal let modifiedLabel = PropertiesController.valueLabel()
    internal let pathLabel = PropertiesController.valueLabel()
    internal let revealButton = NSButton(title: String(localized: "Show in Finder"), target: nil, action: nil)
    internal let sizeLabel = PropertiesController.valueLabel()
    /// Shows instead of the properties when there is no note, or none of them shows here.
    internal let emptyLabel = NSTextField(labelWithString: "")
    /// The note behind the popup, or nil without one.
    internal var properties: () -> NoteProperties? = { nil }
    /// Gives the note another sharing, or takes its own away for nil.
    internal var onSetSharing: (NoteSharing?) -> Void = { _ in }
    /// Takes a context or a tag out of the note.
    internal var onRemoveMention: (Mention) -> Void = { _ in }
    /// Called with a note's file to show in the Finder.
    internal var onReveal: (URL) -> Void = { _ in }
    /// The font of everything, asked for each time the properties load.
    internal var font: () -> NSFont = { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
    /// Called when the popup opened or closed.
    internal var onVisibilityChange: (Bool) -> Void = { _ in }
    internal var propertiesDisplay = PropertiesDisplay() {
        didSet {
            self.sharingButton.standard = self.propertiesDisplay.standardSharing
        }
    }
    internal private(set) var loadTask: Task<Void, Never>?
    private var loadCount = 0
    private var file: NoteProperties.File?
    private let grid: NSGridView
    private let mentionWidth: NSLayoutConstraint

    internal init(isFloating: Bool = false) {
        self.panel = PropertiesPanel(title: String(localized: "Properties"), width: Self.width, contentHeight: 60, isFloating: isFloating)
        let file = NSStackView(views: [self.pathLabel, self.revealButton])
        file.alignment = .centerY
        file.spacing = 10
        // One row for each `NoteProperty`, in their order.
        self.grid = NSGridView(views: [
            [Self.nameLabel(NoteProperty.sharing.label), self.sharingButton],
            [Self.nameLabel(String(localized: "Tags:")), self.mentionBar],
            [Self.nameLabel(NoteProperty.created.label), self.createdLabel],
            [Self.nameLabel(NoteProperty.modified.label), self.modifiedLabel],
            [Self.nameLabel(NoteProperty.file.label), file],
            [Self.nameLabel(NoteProperty.size.label), self.sizeLabel]
        ])
        self.mentionWidth = self.mentionBar.widthAnchor.constraint(equalToConstant: 0)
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
        self.mentionBar.onRemove = { [weak self] mention in
            self?.onRemoveMention(mention)
            self?.reload()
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
        self.grid.rowSpacing = Self.rowSpacing
        self.grid.columnSpacing = Self.columnSpacing
        self.grid.rowAlignment = .firstBaseline
        // A button's baseline isn't where its text is at every size, so this row is lined up by its middle.
        let fileRow = self.grid.cell(for: self.revealButton)?.row
        fileRow?.rowAlignment = .none
        fileRow?.yPlacement = .center
        self.grid.setContentHuggingPriority(SettingsLayout.gridHugging, for: .vertical)
        let content = self.panel.content
        for view in [self.grid, self.emptyLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            self.mentionWidth,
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
        let nameWidth = names.map(\.fittingSize.width).reduce(0, max)
        self.grid.column(at: 0).width = nameWidth
        // The chips need their width before the first layout, or the height of their rows wouldn't be known for the panel's.
        self.mentionWidth.constant = Self.width - 2 * Self.margin - Self.columnSpacing - nameWidth
        self.mentionBar.setFrameSize(NSSize(width: self.mentionWidth.constant, height: self.mentionBar.frame.height))
        self.mentionBar.pointSize = font.pointSize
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
            let values = await NotePropertyValues.load(for: properties)
            if number == self.loadCount {
                self.createdLabel.stringValue = Self.text(for: values.created)
                self.modifiedLabel.stringValue = Self.text(for: values.modified)
                self.sizeLabel.stringValue = values.size.text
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
        self.panel.canSetSharing = properties?.isEditable == true
        self.sharingButton.own = properties?.sharing
        self.sharingButton.isEnabled = self.panel.canSetSharing
        self.pathLabel.stringValue = file?.path ?? ""
        self.pathLabel.toolTip = file?.path
        let mentions = self.propertiesDisplay[.mentions].isInPopup == true ? properties?.mentions ?? [] : []
        self.mentionBar.show(mentions.map { ShownMention(mention: $0.mention, isRemovable: $0.isRemovable == true && properties?.isEditable == true) })
        let hasRows = self.showRows(hasFile: file != nil)
        self.emptyLabel.stringValue = properties == nil ? String(localized: "No Note Selected") : String(localized: "The properties show in the note header.")
        self.grid.isHidden = properties == nil || hasRows == false
        self.emptyLabel.isHidden = self.grid.isHidden == false
        let shown: NSView = self.grid.isHidden == true ? self.emptyLabel : self.grid
        self.panel.contentHeight = shown.fittingSize.height.rounded(.up) + 2 * Self.margin
    }

    /// Hides the rows without a value and those the settings leave out. Returns whether any is left.
    private func showRows(hasFile: Bool) -> Bool {
        var hidden = Set(NoteProperty.allCases.filter { self.propertiesDisplay[$0].isInPopup == false })
        if hasFile == false {
            hidden.formUnion([.created, .modified, .file])
        }
        if self.mentionBar.mentions.isEmpty == true {
            hidden.insert(.mentions)
        }
        for (index, property) in NoteProperty.allCases.enumerated() {
            self.grid.row(at: index).isHidden = hidden.contains(property)
        }
        return hidden.count < NoteProperty.allCases.count
    }

    private static func text(for date: Date?) -> String {
        return date.map { $0.formatted(date: .long, time: .shortened) } ?? Self.unknown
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
