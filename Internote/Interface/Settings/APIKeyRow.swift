import AppKit

/// One provider's API key in the AI tab: a field to enter it, and below whether one is stored and works. A stored key never shows again,
/// only its last four characters.
@MainActor
internal final class APIKeyRow: NSObject {
    private static let fieldWidth: CGFloat = 240
    /// Two lines of a note, so the window keeps its height whatever there is to say.
    private static let statusHeight: CGFloat = 28

    internal let provider: ProviderID
    internal let keyField = NSSecureTextField()
    internal let saveButton = NSButton(title: String(localized: "Save"), target: nil, action: nil)
    internal let removeButton = NSButton(title: String(localized: "Remove"), target: nil, action: nil)
    internal let statusLabel = SettingsLayout.note("")
    /// Called after the stored key changed.
    internal var onChange: () -> Void = {}

    private let keychain: KeychainStore

    internal init(provider: ProviderID, keychain: SecItemAPI) {
        self.provider = provider
        self.keychain = KeychainStore(api: keychain, configuration: provider.keychain)
        super.init()
        let name = String(localized: "\(provider.displayName) API Key")
        self.keyField.placeholderString = name
        self.keyField.setAccessibilityLabel(name)
        self.keyField.target = self
        self.keyField.action = #selector(self.save(_:))
        // Only Return stores the key, not leaving the field.
        self.keyField.cell?.sendsActionOnEndEditing = false
        self.saveButton.target = self
        self.saveButton.action = #selector(self.save(_:))
        self.removeButton.target = self
        self.removeButton.action = #selector(self.remove(_:))
        self.removeButton.setAccessibilityLabel(String(localized: "Remove \(name)"))
        self.keyField.widthAnchor.constraint(equalToConstant: Self.fieldWidth).isActive = true
        self.statusLabel.heightAnchor.constraint(equalToConstant: Self.statusHeight).isActive = true
    }

    /// The field and its buttons on one line.
    internal func makeControls() -> NSStackView {
        let stack = NSStackView(views: [self.keyField, self.saveButton, self.removeButton])
        stack.spacing = 8
        return stack
    }

    /// Shows whether a key is stored, and what its provider answered; nil while it is being asked.
    internal func show(_ result: Result<[ModelInfo], AIError>?) -> Void {
        let key: String?
        do {
            key = try self.keychain.readKey()
        }
        catch {
            self.removeButton.isEnabled = false
            self.show(problem: .keychainUnavailable)
            return
        }
        self.removeButton.isEnabled = key != nil
        guard let key = key else {
            self.show(String(localized: "No key stored."))
            return
        }
        let stored = String(localized: "Stored key: \(APIKeyFormat.masked(key)).")
        switch result {
            case nil:
                self.show("\(stored) \(String(localized: "Loading the models…"))")
            case .success(let models):
                self.show("\(stored) \(String(localized: "Models to choose from: \(models.count)."))")
            case .failure(let error):
                self.show("\(stored) \(error.message(for: self.provider))", isProblem: true)
        }
    }

    private func show(problem: AIError) -> Void {
        self.show(problem.message(for: self.provider), isProblem: true)
    }

    private func show(_ text: String, isProblem: Bool = false) -> Void {
        self.statusLabel.stringValue = text
        self.statusLabel.textColor = isProblem == true ? .systemRed : .secondaryLabelColor
    }

    @objc internal func save(_ sender: Any?) -> Void {
        let key = APIKeyFormat.normalized(self.keyField.stringValue)
        guard key.isEmpty == false else {
            return
        }
        if let problem = self.provider.api.problem(withKey: key) {
            self.show(problem: problem)
            return
        }
        self.change {
            try self.keychain.saveKey(key)
            self.keyField.stringValue = ""
        }
    }

    @objc internal func remove(_ sender: Any?) -> Void {
        self.change {
            try self.keychain.removeKey()
        }
    }

    private func change(_ change: () throws -> Void) -> Void {
        do {
            try change()
            self.onChange()
        }
        catch {
            self.show(problem: .keychainUnavailable)
        }
    }
}
