import AppKit

/// The websites a model may read without asking, in the AI tab: a field to add one, and the list to remove them from.
@MainActor
internal final class AllowedWebsitesRow: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private static let fieldWidth: CGFloat = 240
    private static let listHeight: CGFloat = 96

    internal let field = NSTextField()
    internal let addButton = NSButton(title: String(localized: "Add"), target: nil, action: nil)
    internal let removeButton = NSButton(title: String(localized: "Remove"), target: nil, action: nil)
    internal let tableView = NSTableView()
    internal let list = NSScrollView()
    internal let noteLabel = SettingsLayout.note("")
    private let preferences: Preferences
    private var domains: [WebDomain] = []

    internal init(preferences: Preferences) {
        self.preferences = preferences
        super.init()
        let name = String(localized: "Website to always allow")
        self.field.placeholderString = "github.com"
        self.field.setAccessibilityLabel(name)
        self.field.target = self
        self.field.action = #selector(self.add(_:))
        // Only Return adds a website, not leaving the field.
        self.field.cell?.sendsActionOnEndEditing = false
        self.addButton.target = self
        self.addButton.action = #selector(self.add(_:))
        self.removeButton.target = self
        self.removeButton.action = #selector(self.remove(_:))
        self.removeButton.setAccessibilityLabel(String(localized: "Remove the selected websites"))
        self.tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("website")))
        self.tableView.headerView = nil
        self.tableView.allowsMultipleSelection = true
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.setAccessibilityLabel(String(localized: "Websites that are always allowed"))
        self.list.documentView = self.tableView
        self.list.borderType = .bezelBorder
        self.list.hasVerticalScroller = true
        self.list.autohidesScrollers = true
        NSLayoutConstraint.activate([
            self.field.widthAnchor.constraint(equalToConstant: Self.fieldWidth), self.list.heightAnchor.constraint(equalToConstant: Self.listHeight),
            self.list.widthAnchor.constraint(equalToConstant: SettingsLayout.controlColumnWidth)
        ])
        self.refresh()
    }

    /// The field and its buttons on one line.
    internal func makeControls() -> NSStackView {
        let stack = NSStackView(views: [self.field, self.addButton, self.removeButton])
        stack.spacing = 8
        return stack
    }

    /// Shows the stored websites, also after one was added in the popup for AI queries.
    internal func refresh() -> Void {
        self.domains = self.preferences.allowedDomains
        self.tableView.reloadData()
        self.selectionChanged()
        self.showNote()
    }

    private func showNote(isProblem: Bool = false) -> Void {
        self.noteLabel.stringValue =
            isProblem == true
            ? String(localized: "This is no website that can be allowed. Enter a name such as github.com, without a port, or paste an address.")
            : String(localized: "AI queries can open any page on these websites and their subdomains without asking you. You are asked about every other page, and about every note.")
        self.noteLabel.textColor = isProblem == true ? .systemRed : .secondaryLabelColor
    }

    private func selectionChanged() -> Void {
        self.removeButton.isEnabled = self.tableView.selectedRowIndexes.isEmpty == false
    }

    @objc internal func add(_ sender: Any?) -> Void {
        guard self.field.stringValue.isEmpty == false else {
            return
        }
        // It stays there to be corrected.
        guard let domain = WebDomain(self.field.stringValue) else {
            self.showNote(isProblem: true)
            return
        }
        self.preferences.allowedDomains.append(domain)
        self.field.stringValue = ""
        self.refresh()
    }

    @objc internal func remove(_ sender: Any?) -> Void {
        let removed = Set(self.tableView.selectedRowIndexes.map { self.domains[$0] })
        self.preferences.allowedDomains.removeAll { removed.contains($0) }
        self.refresh()
    }

    // MARK: - List

    internal func numberOfRows(in tableView: NSTableView) -> Int {
        return self.domains.count
    }

    internal func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let label = NSTextField(labelWithString: self.domains[row].name)
        label.lineBreakMode = .byTruncatingMiddle
        label.toolTip = self.domains[row].name
        return label
    }

    internal func tableViewSelectionDidChange(_ notification: Notification) {
        self.selectionChanged()
    }
}
