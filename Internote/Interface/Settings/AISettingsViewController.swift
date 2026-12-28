import AppKit

/// The AI tab: the providers' API keys, and which model answers AI queries. The models come from the providers, which are only asked while
/// this tab is open and has a key for them.
@MainActor
internal final class AISettingsViewController: NSViewController, SettingsPane {
    private static let popUpWidth: CGFloat = 240

    internal let rows: [APIKeyRow]
    internal let websites: AllowedWebsitesRow
    internal let providerPopUp = NSPopUpButton()
    internal let modelPopUp = NSPopUpButton()
    internal let effortPopUp = NSPopUpButton()
    /// The sharing of notes without one of their own.
    internal let sharingPopUp = NSPopUpButton()
    /// Called when the sharing of unmarked notes was changed.
    internal var onSharingChange: () -> Void = {}
    internal private(set) var loadTask: Task<Void, Never>?

    private let preferences: Preferences
    private let catalog: ModelCatalog

    internal init(preferences: Preferences, catalog: ModelCatalog, keychain: SecItemAPI) {
        self.preferences = preferences
        self.catalog = catalog
        self.rows = ProviderID.allCases.map { APIKeyRow(provider: $0, keychain: keychain) }
        self.websites = AllowedWebsitesRow(preferences: preferences)
        super.init(nibName: nil, bundle: nil)
        catalog.onChange = { [weak self] in
            self?.refresh()
        }
        for row in self.rows {
            row.onChange = { [weak self, provider = row.provider] in
                self?.load { await $0.load(provider) }
            }
        }
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "AI")
    }

    internal var paneSymbolName: String {
        return "sparkles"
    }

    override internal func loadView() {
        let actions = [
            (self.providerPopUp, #selector(self.providerChanged(_:))), (self.modelPopUp, #selector(self.modelChanged(_:))), (self.effortPopUp, #selector(self.effortChanged(_:))),
            (self.sharingPopUp, #selector(self.sharingChanged(_:)))
        ]
        for (popUp, action) in actions {
            popUp.autoenablesItems = false
            popUp.target = self
            popUp.action = action
            popUp.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
        }
        var gridRows = self.rows.flatMap { row -> [[NSView]] in
            return [[SettingsLayout.label("\(row.provider.displayName):"), row.makeControls()], [NSGridCell.emptyContentView, row.statusLabel]]
        }
        let firstMenu = gridRows.count
        gridRows += [
            [SettingsLayout.label(String(localized: "Provider:")), self.providerPopUp],
            [SettingsLayout.label(String(localized: "Model:")), self.modelPopUp],
            [SettingsLayout.label(String(localized: "Effort:")), self.effortPopUp],
            [
                NSGridCell.emptyContentView,
                SettingsLayout.note(
                    String(
                        localized:
                            "Your notes stay on this Mac until you ask an AI query. Then your message, the notes you attach, and the links you allow to be read go to the provider chosen here. This tab only asks for the list of models. The keys are in your keychain, which iCloud can sync to your other Macs."
                    ))
            ]
        ]
        let sharingRow = gridRows.count
        gridRows += [
            [SettingsLayout.label(String(localized: "Unmarked Notes:")), self.sharingPopUp],
            [
                NSGridCell.emptyContentView,
                SettingsLayout.note(
                    String(
                        localized:
                            "The lock beside a note’s title says whether the note may be shared: a public one may, a protected one only after you agree, a private one never. This is the choice for notes that don’t say."
                    ))
            ]
        ]
        let firstWebsite = gridRows.count
        gridRows += [
            [SettingsLayout.label(String(localized: "Always Allow:")), self.websites.makeControls()], [NSGridCell.emptyContentView, self.websites.list],
            [NSGridCell.emptyContentView, self.websites.noteLabel]
        ]
        let grid = SettingsLayout.grid(gridRows)
        for index in [2, firstMenu, sharingRow - 1, sharingRow, firstWebsite] {
            SettingsLayout.startGroup(at: index, in: grid)
        }
        self.view = SettingsLayout.container(for: grid, isCentered: true)
        self.refresh()
    }

    /// Asks for the models each time the tab opens: a key may have come through iCloud, or a model may be new.
    override internal func viewWillAppear() {
        super.viewWillAppear()
        self.load { await $0.load() }
    }

    private func load(_ load: @escaping @MainActor (ModelCatalog) async -> Void) -> Void {
        self.loadTask = Task {
            await load(self.catalog)
            let choice = self.preferences.modelChoice
            let adjusted = self.catalog.adjusted(choice)
            if adjusted != choice {
                self.preferences.modelChoice = adjusted
                self.refresh()
            }
        }
    }

    // MARK: - Showing

    internal func refresh() -> Void {
        guard self.isViewLoaded == true else {
            return
        }
        for row in self.rows {
            row.show(self.catalog.results[row.provider])
        }
        let choice = self.preferences.modelChoice
        self.showProviders(of: choice)
        self.showModels(of: choice)
        self.showEfforts(of: choice)
        self.sharingPopUp.removeAllItems()
        for sharing in NoteSharing.allCases {
            self.add(sharing.displayName, value: sharing.rawValue, to: self.sharingPopUp)
        }
        self.select(self.preferences.standardSharing.rawValue, in: self.sharingPopUp)
    }

    private func showProviders(of choice: ModelChoice) -> Void {
        self.providerPopUp.removeAllItems()
        for provider in ProviderID.allCases {
            self.add(provider.displayName, value: provider.rawValue, to: self.providerPopUp)
            self.providerPopUp.lastItem?.isEnabled = self.catalog.isMissingKey(provider) == false
        }
        self.select(choice.provider.rawValue, in: self.providerPopUp)
        self.providerPopUp.isEnabled = ProviderID.allCases.contains { self.catalog.isMissingKey($0) == false }
    }

    private func showModels(of choice: ModelChoice) -> Void {
        self.modelPopUp.removeAllItems()
        let models = self.catalog.models(of: choice.provider)
        self.modelPopUp.isEnabled = models.isEmpty == false
        guard self.catalog.isMissingKey(choice.provider) == false else {
            self.add(String(localized: "Save an API key first"), value: nil, to: self.modelPopUp)
            return
        }
        // Without its list, as when offline, the chosen model still shows.
        if self.catalog.model(of: choice) == nil {
            self.add(choice.model, value: choice.model, to: self.modelPopUp)
        }
        for model in models {
            self.add(model.name, value: model.id, to: self.modelPopUp)
        }
        self.select(choice.model, in: self.modelPopUp)
    }

    private func showEfforts(of choice: ModelChoice) -> Void {
        self.effortPopUp.removeAllItems()
        self.add(String(localized: "Model’s Default"), value: nil, to: self.effortPopUp)
        let efforts = self.catalog.model(of: choice)?.efforts ?? choice.effort.map { [$0] } ?? []
        for effort in efforts {
            self.add(effort.displayName, value: effort.rawValue, to: self.effortPopUp)
        }
        self.select(choice.effort?.rawValue, in: self.effortPopUp)
        self.effortPopUp.isEnabled = self.modelPopUp.isEnabled == true && efforts.isEmpty == false
    }

    /// Adds an item directly to the menu: the pop-up button's own method removes another one with the same title.
    private func add(_ title: String, value: String?, to popUp: NSPopUpButton) -> Void {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.representedObject = value
        popUp.menu?.addItem(item)
    }

    private func select(_ value: String?, in popUp: NSPopUpButton) -> Void {
        popUp.select(popUp.itemArray.first { $0.representedObject as? String == value })
    }

    // MARK: - Choosing

    @objc internal func providerChanged(_ sender: Any?) -> Void {
        self.choose(self.providerPopUp) { value, choice in
            return ProviderID(rawValue: value).map { $0 == choice.provider ? choice : self.catalog.standardChoice(for: $0) }
        }
    }

    /// The effort stays when the other model accepts it too.
    @objc internal func modelChanged(_ sender: Any?) -> Void {
        self.choose(self.modelPopUp) { value, choice in
            return self.catalog.adjusted(ModelChoice(provider: choice.provider, model: value, effort: choice.effort))
        }
    }

    @objc internal func effortChanged(_ sender: Any?) -> Void {
        var choice = self.preferences.modelChoice
        choice.effort = (self.effortPopUp.selectedItem?.representedObject as? String).flatMap(ReasoningEffort.init(rawValue:))
        self.preferences.modelChoice = choice
        self.refresh()
    }

    @objc internal func sharingChanged(_ sender: Any?) -> Void {
        if let sharing = (self.sharingPopUp.selectedItem?.representedObject as? String).flatMap(NoteSharing.init(rawValue:)) {
            self.preferences.standardSharing = sharing
            self.onSharingChange()
        }
    }

    private func choose(_ popUp: NSPopUpButton, _ change: (String, ModelChoice) -> ModelChoice?) -> Void {
        if let value = popUp.selectedItem?.representedObject as? String, let choice = change(value, self.preferences.modelChoice) {
            self.preferences.modelChoice = choice
        }
        self.refresh()
    }
}
