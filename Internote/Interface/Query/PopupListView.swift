import AppKit

/// The list below a popup's field, and a row under it that says how many there are and which keys work. The focus stays in the field: the arrows,
/// Return, and clicks are its owner's.
@MainActor
internal final class PopupListView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    /// What a row shows, and what VoiceOver says for it.
    internal struct Row {
        internal let makeView: @MainActor () -> NSTableCellView
        internal let spoken: String
    }

    internal static let statusHeight: CGFloat = 30
    internal static let padding: CGFloat = 6
    /// The list is never higher than this many notes; then it scrolls.
    internal static let maximumRows = 8

    internal let tableView = NSTableView()
    internal let statusLabel = NSTextField(labelWithString: "")
    internal let keysLabel = NSTextField(labelWithString: "")
    /// Called with the row that was clicked.
    internal var onClick: (Int) -> Void = { _ in }
    /// Reads a text to VoiceOver users: the focus stays in the field, so the list's selection isn't read by itself.
    internal var announce: @MainActor (String) -> Void = NSAccessibility.announce
    /// The row of the click the list is handling; a seam, since tests can't click.
    internal var clickedRow: (NSTableView) -> Int = { tableView in
        return tableView.clickedRow
    }
    internal private(set) var rows: [Row] = []
    private let scrollView = NSScrollView()

    internal init(label: String) {
        super.init(frame: .zero)
        self.tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("row")))
        self.tableView.headerView = nil
        self.tableView.style = .plain
        self.tableView.backgroundColor = .clear
        self.tableView.rowHeight = QueryResultView.height
        self.tableView.intercellSpacing = .zero
        self.tableView.refusesFirstResponder = true
        self.tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.target = self
        self.tableView.action = #selector(self.clicked(_:))
        self.tableView.setAccessibilityLabel(label)
        self.layOut()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    private func layOut() -> Void {
        self.scrollView.documentView = self.tableView
        self.scrollView.drawsBackground = false
        self.scrollView.hasVerticalScroller = true
        self.scrollView.autohidesScrollers = true
        self.statusLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        self.statusLabel.lineBreakMode = .byTruncatingTail
        self.statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.keysLabel.font = self.statusLabel.font
        self.keysLabel.textColor = .tertiaryLabelColor
        let separator = NSBox()
        separator.boxType = .separator
        for view in [separator, self.scrollView, self.statusLabel, self.keysLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(view)
        }
        // Without rows there is no room for the list, not even for its padding.
        let listBottom = self.scrollView.bottomAnchor.constraint(equalTo: self.bottomAnchor, constant: -Self.statusHeight)
        listBottom.priority = PopupPanel.flexiblePriority
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: self.topAnchor),
            separator.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            self.scrollView.topAnchor.constraint(equalTo: self.topAnchor, constant: Self.padding),
            self.scrollView.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.padding),
            self.scrollView.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -Self.padding),
            listBottom,
            self.statusLabel.centerYAnchor.constraint(equalTo: self.bottomAnchor, constant: -Self.statusHeight / 2),
            self.statusLabel.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 16),
            self.statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: self.keysLabel.leadingAnchor, constant: -12),
            self.keysLabel.centerYAnchor.constraint(equalTo: self.statusLabel.centerYAnchor),
            self.keysLabel.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -16)
        ])
    }

    /// Fills the content of a panel with the list.
    internal func fill(_ content: NSView) -> Void {
        self.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(self)
        NSLayoutConstraint.activate([
            self.topAnchor.constraint(equalTo: content.topAnchor),
            self.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            self.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            self.trailingAnchor.constraint(equalTo: content.trailingAnchor)
        ])
    }

    // MARK: - Rows

    /// Shows other rows of this height in a panel, which gets as high as they need, and selects one.
    internal func show(_ rows: [Row], height: CGFloat = QueryResultView.height, selecting row: Int, in panel: PopupPanel) -> Void {
        self.rows = rows
        self.tableView.rowHeight = height
        self.tableView.reloadData()
        let list = min(CGFloat(rows.count) * height, CGFloat(Self.maximumRows) * QueryResultView.height)
        panel.contentHeight = Self.statusHeight + (rows.isEmpty == true ? 0 : list + Self.padding)
        panel.contentView?.layoutSubtreeIfNeeded()
        self.tableView.sizeLastColumnToFit()
        self.keysLabel.isHidden = rows.isEmpty
        if rows.isEmpty == false {
            self.select(row)
        }
    }

    /// The selected row; nil without rows.
    internal var selectedRow: Int? {
        return self.rows.indices.contains(self.tableView.selectedRow) == true ? self.tableView.selectedRow : nil
    }

    private func select(_ row: Int) -> Void {
        self.tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        self.tableView.scrollRowToVisible(row)
    }

    internal func moveSelection(by offset: Int) -> Void {
        guard self.rows.isEmpty == false else {
            return
        }
        let row = min(max(self.tableView.selectedRow + offset, 0), self.rows.count - 1)
        self.select(row)
        self.announce(self.rows[row].spoken)
    }

    /// Says something in the row below the list, and reads it out while its panel shows.
    internal func say(_ text: String, isError: Bool = false, isShown: Bool) -> Void {
        self.statusLabel.textColor = isError == true ? .systemRed : .secondaryLabelColor
        if self.statusLabel.stringValue != text {
            self.statusLabel.stringValue = text
            if isShown == true {
                self.announce(text)
            }
        }
    }

    @objc internal func clicked(_ sender: Any?) -> Void {
        let row = self.clickedRow(self.tableView)
        if self.rows.indices.contains(row) == true {
            self.onClick(row)
        }
    }

    // MARK: - Table

    internal func numberOfRows(in tableView: NSTableView) -> Int {
        return self.rows.count
    }

    internal func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return MentionRowView()
    }

    internal func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        return self.rows[row].makeView()
    }
}
