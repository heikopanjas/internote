import AppKit

/// The sheet for custom spacings, in a group each for lines, paragraphs, and characters. Every change is reported as it is made, so open
/// notes show it; Cancel reports the settings the sheet opened with.
///
/// The settings keep the spacings as fractions of the text size, and the sheet shows most of them in points of the size in use.
@MainActor
internal final class SpacingSheetController: NSViewController {
    private static let margin: CGFloat = 28
    private static let rowSpacing: CGFloat = 10
    /// The space above a group's line and between the line and the group's name.
    private static let groupSpacing: CGFloat = 14

    internal let multipleField: NumberField
    internal let minimumField: NumberField
    internal let maximumField: NumberField
    internal let betweenField: NumberField
    internal let beforeField: NumberField
    internal let afterField: NumberField
    internal let charactersField: NumberField
    internal let okButton = NSButton(title: String(localized: "OK"), target: nil, action: nil)
    internal let cancelButton = NSButton(title: String(localized: "Cancel"), target: nil, action: nil)

    private let opened: TypographySettings
    private var settings: TypographySettings
    private let onChange: (TypographySettings) -> Void

    internal init(settings: TypographySettings, onChange: @escaping (TypographySettings) -> Void) {
        self.opened = settings
        self.settings = settings
        self.onChange = onChange
        func points(_ label: String) -> NumberField {
            return NumberField(label: label, range: CustomLineSpacing.range, step: 1, unit: String(localized: "pt"), factor: settings.pointSize)
        }
        self.multipleField = NumberField(
            label: String(localized: "Line Height"), range: CustomLineSpacing.multiples, step: 0.05, unit: String(localized: "× the font's height"))
        self.minimumField = points(String(localized: "Minimum Line Height"))
        self.maximumField = points(String(localized: "Maximum Line Height"))
        self.betweenField = points(String(localized: "Space between Lines"))
        self.beforeField = points(String(localized: "Space before Paragraphs"))
        self.afterField = points(String(localized: "Space after Paragraphs"))
        self.charactersField = NumberField(
            label: String(localized: "Space between Characters"), range: TypographySettings.characterSpacings, step: 0.5,
            unit: String(localized: "% of the text size"), factor: 100)
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal func loadView() {
        self.connect(self.multipleField, \.lines.multiple)
        self.connect(self.minimumField, \.lines.minimum)
        self.connect(self.maximumField, \.lines.maximum)
        self.connect(self.betweenField, \.lines.between)
        self.connect(self.beforeField, \.paragraphs.before)
        self.connect(self.afterField, \.paragraphs.after)
        self.connect(self.charactersField, \.characterSpacingFraction)
        let limits = NSTextField(labelWithString: String(localized: "0 means no limit. The same height in both is an exact one."))
        limits.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        limits.textColor = .secondaryLabelColor

        let grid = NSGridView(numberOfColumns: 2, rows: 0)
        grid.rowSpacing = Self.rowSpacing
        grid.columnSpacing = 12
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        Self.addGroup(
            String(localized: "Lines"),
            [
                (String(localized: "Line height:"), self.multipleField), (String(localized: "Minimum height:"), self.minimumField),
                (String(localized: "Maximum height:"), self.maximumField), ("", limits), (String(localized: "Extra space between lines:"), self.betweenField)
            ], to: grid)
        Self.addGroup(
            String(localized: "Paragraphs"), [(String(localized: "Space before:"), self.beforeField), (String(localized: "Space after:"), self.afterField)], to: grid)
        Self.addGroup(String(localized: "Characters"), [(String(localized: "Space between characters:"), self.charactersField)], to: grid)

        self.okButton.keyEquivalent = "\r"
        self.okButton.target = self
        self.okButton.action = #selector(self.finish(_:))
        self.cancelButton.keyEquivalent = "\u{1B}"
        self.cancelButton.target = self
        self.cancelButton.action = #selector(self.cancel(_:))
        let buttons = NSStackView(views: [self.cancelButton, self.okButton])
        buttons.spacing = 12
        for button in [self.cancelButton, self.okButton] {
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
        }

        let view = NSView()
        for part in [grid, buttons] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: view.topAnchor, constant: Self.margin),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Self.margin),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Self.margin),
            buttons.topAnchor.constraint(equalTo: grid.bottomAnchor, constant: Self.margin),
            buttons.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -Self.margin + 8)
        ])
        self.view = view
        // A sheet takes its size from here, not from the constraints.
        self.preferredContentSize = view.fittingSize
    }

    /// Adds the group's name and its rows, below a line when it isn't the first.
    private static func addGroup(_ name: String, _ rows: [(label: String, control: NSView)], to grid: NSGridView) -> Void {
        if grid.numberOfRows > 0 {
            let line = NSBox()
            line.boxType = .separator
            let row = grid.addRow(with: [line])
            row.mergeCells(in: NSRange(location: 0, length: 2))
            row.cell(at: 0).xPlacement = .fill
            row.rowAlignment = .none
            row.topPadding = Self.groupSpacing
            row.bottomPadding = Self.groupSpacing - Self.rowSpacing
        }
        let title = NSTextField(labelWithString: name)
        title.font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        let heading = grid.addRow(with: [title])
        heading.mergeCells(in: NSRange(location: 0, length: 2))
        heading.cell(at: 0).xPlacement = .leading
        for row in rows {
            grid.addRow(with: [NSTextField(labelWithString: row.label), row.control])
        }
    }

    private func connect(_ field: NumberField, _ path: WritableKeyPath<TypographySettings, Double>) -> Void {
        field.show(self.settings[keyPath: path])
        field.onChange = { [weak self] number in
            self?.set(number, at: path)
        }
    }

    private func set(_ number: Double, at path: WritableKeyPath<TypographySettings, Double>) -> Void {
        self.settings[keyPath: path] = number
        self.onChange(self.settings)
    }

    @objc internal func finish(_ sender: Any?) -> Void {
        self.dismiss(sender)
    }

    @objc internal func cancel(_ sender: Any?) -> Void {
        self.onChange(self.opened)
        self.dismiss(sender)
    }
}
