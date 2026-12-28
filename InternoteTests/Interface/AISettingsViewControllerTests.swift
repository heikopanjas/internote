import AppKit
import Security
import Testing

@testable import Internote

@MainActor
struct AISettingsViewControllerTests {
    static let sonnet = ModelInfo(id: "claude-sonnet-5-6", name: "Claude Sonnet 5.6", efforts: [.low, .medium, .high])
    static let opus = ModelInfo(id: "claude-opus-5-6", name: "Claude Opus 5.6", efforts: [.high, .maximum])
    static let sol = ModelInfo(id: "gpt-6.2-sol", name: "gpt-6.2-sol", efforts: [.low])
    static let other = ModelInfo(id: "gpt-7", name: "gpt-7", efforts: [])

    let store = KeyValueStoreDouble()
    var preferences: Preferences {
        return Preferences(store: self.store)
    }

    func makePane(
        _ keychain: KeychainDouble, claude: Result<[ModelInfo], AIError> = .success([Self.sonnet, Self.opus]), openAI: Result<[ModelInfo], AIError> = .success([Self.sol, Self.other])
    ) async -> AISettingsViewController {
        // Like the live ones, the lists need a key.
        let catalog = ModelCatalog(listings: [
            KeyedListing(provider: .claude, keychain: keychain, result: claude), KeyedListing(provider: .openAI, keychain: keychain, result: openAI)
        ])
        let pane = AISettingsViewController(preferences: self.preferences, catalog: catalog, keychain: keychain.api)
        _ = pane.view
        pane.viewWillAppear()
        await pane.loadTask?.value
        return pane
    }

    struct KeyedListing: ModelListing {
        let provider: ProviderID
        let keychain: KeychainDouble
        let result: Result<[ModelInfo], AIError>

        var defaultModel: String {
            return self.provider.api.defaultModel
        }

        func models() async throws(AIError) -> [ModelInfo] {
            guard self.keychain[self.provider] != nil else {
                throw .missingAPIKey
            }
            return try self.result.get()
        }
    }

    func choose(_ title: String, in popUp: NSPopUpButton) {
        popUp.selectItem(withTitle: title)
        _ = popUp.sendAction(popUp.action, to: popUp.target)
    }

    @Test func withoutKeysTheTabSaysWhatIsMissing() async {
        let pane = await self.makePane(KeychainDouble())
        #expect(pane.paneTitle == "AI")
        #expect(NSImage(systemSymbolName: pane.paneSymbolName, accessibilityDescription: nil) != nil)
        #expect(pane.rows.map(\.provider) == [.claude, .openAI])
        #expect(pane.rows.map(\.statusLabel.stringValue) == ["No key stored.", "No key stored."])
        #expect(pane.rows.map(\.removeButton.isEnabled) == [false, false])
        #expect(pane.modelPopUp.titleOfSelectedItem == "Save an API key first")
        #expect([pane.providerPopUp, pane.modelPopUp, pane.effortPopUp].map(\.isEnabled) == [false, false, false])
        #expect(self.store.writtenKeys.isEmpty == true)
        #expect(AISettingsViewController(coder: NSCoder()) == nil)
    }

    @Test func aKeyIsStoredAndItsModelsCanBeChosen() async {
        let keychain = KeychainDouble()
        let pane = await self.makePane(keychain)
        let row = pane.rows[0]
        row.keyField.stringValue = "  sk-ant-api03-abcd1234\n"
        _ = row.keyField.sendAction(row.keyField.action, to: row.keyField.target)
        #expect(keychain[.claude] == "sk-ant-api03-abcd1234")
        #expect(row.keyField.stringValue == "")
        await pane.loadTask?.value
        #expect(row.statusLabel.stringValue == "Stored key: •••• 1234. Models to choose from: 2.")
        #expect(row.removeButton.isEnabled == true)
        #expect(pane.providerPopUp.titleOfSelectedItem == "Claude")
        #expect(pane.providerPopUp.itemArray.map(\.isEnabled) == [true, false])
        #expect(pane.modelPopUp.itemTitles == ["Claude Sonnet 5.6", "Claude Opus 5.6"])
        #expect(pane.modelPopUp.titleOfSelectedItem == "Claude Sonnet 5.6")
        #expect(pane.effortPopUp.itemTitles == ["Model’s Default", "Low", "Medium", "High"])
        #expect(pane.effortPopUp.titleOfSelectedItem == "Model’s Default")
        row.removeButton.performClick(nil)
        await pane.loadTask?.value
        #expect(keychain[.claude] == nil)
        #expect(row.statusLabel.stringValue == "No key stored.")
    }

    @Test func whatCantBeAKeyIsNotStored() async {
        let keychain = KeychainDouble()
        let pane = await self.makePane(keychain)
        let row = pane.rows[0]
        row.saveButton.performClick(nil)
        #expect(row.statusLabel.stringValue == "No key stored.")
        row.keyField.stringValue = "sk-ant-oat01-token"
        row.saveButton.performClick(nil)
        #expect(keychain[.claude] == nil)
        #expect(row.statusLabel.stringValue == AIError.subscriptionTokenNotSupported.message(for: .claude))
        #expect(row.statusLabel.textColor == .systemRed)
        // It is still there to correct.
        #expect(row.keyField.stringValue == "sk-ant-oat01-token")
        #expect(row.keyField.cell?.sendsActionOnEndEditing == false)
    }

    @Test func modelAndEffortAreChosen() async {
        let pane = await self.makePane(KeychainDouble([.claude: "sk-ant-api03-abcd1234", .openAI: "sk-abcd5678"]))
        self.choose("High", in: pane.effortPopUp)
        #expect(self.preferences.modelChoice == ModelChoice(provider: .claude, model: "claude-sonnet-5-6", effort: .high))
        // The other model accepts it too.
        self.choose("Claude Opus 5.6", in: pane.modelPopUp)
        #expect(self.preferences.modelChoice == ModelChoice(provider: .claude, model: "claude-opus-5-6", effort: .high))
        self.choose("Maximum", in: pane.effortPopUp)
        self.choose("Claude Sonnet 5.6", in: pane.modelPopUp)
        #expect(self.preferences.modelChoice == ModelChoice(provider: .claude, model: "claude-sonnet-5-6"))
        self.choose("Claude", in: pane.providerPopUp)
        #expect(self.preferences.modelChoice.model == "claude-sonnet-5-6")
        self.choose("OpenAI", in: pane.providerPopUp)
        #expect(self.preferences.modelChoice == ModelChoice(provider: .openAI, model: "gpt-6.2-sol"))
        self.choose("gpt-7", in: pane.modelPopUp)
        #expect(pane.effortPopUp.isEnabled == false)
        #expect(pane.effortPopUp.itemTitles == ["Model’s Default"])
    }

    @Test func theSharingOfUnmarkedNotesIsChosen() async {
        let pane = await self.makePane(KeychainDouble())
        #expect(pane.sharingPopUp.itemTitles == ["Public", "Protected", "Private"])
        #expect(pane.sharingPopUp.titleOfSelectedItem == "Protected")
        self.choose("Public", in: pane.sharingPopUp)
        var changes = 0
        pane.onSharingChange = { changes += 1 }
        self.choose("Private", in: pane.sharingPopUp)
        #expect(changes == 1)
        #expect(self.preferences.standardSharing == .private)
        pane.refresh()
        #expect(pane.sharingPopUp.titleOfSelectedItem == "Private")
        pane.sharingPopUp.select(nil)
        pane.sharingChanged(nil)
        #expect(self.preferences.standardSharing == .private)
    }

    @Test func aRejectedKeySaysSoAndTheChosenModelStays() async {
        self.preferences.modelChoice = ModelChoice(provider: .claude, model: "claude-opus-5-6", effort: .maximum)
        let pane = await self.makePane(KeychainDouble([.claude: "sk-ant-api03-abcd1234"]), claude: .failure(.rejectedAPIKey))
        #expect(pane.rows[0].statusLabel.stringValue == "Stored key: •••• 1234. Claude rejected the API key.")
        #expect(pane.rows[0].statusLabel.textColor == .systemRed)
        #expect(pane.modelPopUp.titleOfSelectedItem == "claude-opus-5-6")
        #expect(pane.effortPopUp.titleOfSelectedItem == "Maximum")
        #expect([pane.providerPopUp, pane.modelPopUp, pane.effortPopUp].map(\.isEnabled) == [true, false, false])
        #expect(self.preferences.modelChoice.effort == .maximum)
    }

    @Test func theProviderWithAKeyIsChosen() async {
        let pane = await self.makePane(KeychainDouble([.openAI: "sk-abcd5678"]))
        #expect(self.preferences.modelChoice == ModelChoice(provider: .openAI, model: "gpt-6.2-sol"))
        #expect(pane.providerPopUp.titleOfSelectedItem == "OpenAI")
        #expect(pane.modelPopUp.titleOfSelectedItem == "gpt-6.2-sol")
    }

    @Test func aKeychainThatFailsIsReported() async {
        let pane = await self.makePane(KeychainDouble([.claude: "sk-ant-api03-abcd1234"], failure: errSecMissingEntitlement))
        let row = pane.rows[0]
        #expect(row.statusLabel.stringValue == AIError.keychainUnavailable.message(for: .claude))
        #expect(row.removeButton.isEnabled == false)
        row.keyField.stringValue = "sk-ant-api03-new"
        row.saveButton.performClick(nil)
        #expect(row.statusLabel.textColor == .systemRed)
        #expect(row.keyField.stringValue == "sk-ant-api03-new")
    }

    @Test func websitesAreAddedAndRemoved() async throws {
        let websites = await self.makePane(KeychainDouble()).websites
        let hint = websites.noteLabel.stringValue
        websites.addButton.performClick(nil)
        #expect(self.preferences.allowedDomains.isEmpty == true)
        for text in ["https://github.com/heikopanjas", "orgmode.org", "github.com", "gnu.org"] {
            websites.field.stringValue = text
            _ = websites.field.sendAction(websites.field.action, to: websites.field.target)
            #expect(websites.field.stringValue == "")
        }
        #expect(self.preferences.allowedDomains.map(\.name) == ["github.com", "gnu.org", "orgmode.org"])
        #expect(websites.tableView.numberOfRows == 3)
        let cell = try #require(websites.tableView.view(atColumn: 0, row: 1, makeIfNecessary: true) as? NSTextField)
        #expect(cell.stringValue == "gnu.org")
        // What is no website stays in the field to be corrected.
        websites.field.stringValue = "localhost"
        websites.addButton.performClick(nil)
        #expect(websites.field.stringValue == "localhost")
        #expect(websites.noteLabel.textColor == .systemRed)
        #expect(websites.noteLabel.stringValue != hint)
        #expect(websites.removeButton.isEnabled == false)
        websites.tableView.selectRowIndexes([0, 2], byExtendingSelection: false)
        #expect(websites.removeButton.isEnabled == true)
        websites.removeButton.performClick(nil)
        #expect(self.preferences.allowedDomains.map(\.name) == ["gnu.org"])
        #expect(websites.tableView.numberOfRows == 1)
        #expect(websites.removeButton.isEnabled == false)
        #expect(websites.noteLabel.stringValue == hint)
    }

    /// Opening Settings on another tab contacts nobody.
    @Test func providersAreOnlyAskedWhenTheTabShows() {
        let keychain = KeychainDouble([.claude: "sk-ant-api03-abcd1234"])
        let catalog = ModelCatalog(listings: [])
        let pane = AISettingsViewController(preferences: self.preferences, catalog: catalog, keychain: keychain.api)
        pane.refresh()
        #expect(pane.isViewLoaded == false)
        _ = pane.view
        pane.refresh()
        #expect(pane.loadTask == nil)
        #expect(pane.rows[0].statusLabel.stringValue == "Stored key: •••• 1234. Loading the models…")
        #expect(pane.view.fittingSize.width == SettingsLayout.paneWidth)
    }
}
