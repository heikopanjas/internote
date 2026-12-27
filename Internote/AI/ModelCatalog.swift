/// The models that can be chosen: each provider's own list for its stored key.
@MainActor
internal final class ModelCatalog {
    private let listings: [any ModelListing]
    /// What each provider answered; nothing until it did.
    internal private(set) var results: [ProviderID: Result<[ModelInfo], AIError>] = [:] {
        didSet {
            self.onChange()
        }
    }
    /// Called when a provider is asked, and when it answered.
    internal var onChange: () -> Void = {}
    /// Counts the loads of each provider: a key can change while its list is loading, and then only the latest answer counts.
    private var loads: [ProviderID: Int] = [:]

    internal init(listings: [any ModelListing]) {
        self.listings = listings
    }

    /// Loads all lists at once.
    internal func load() async -> Void {
        await withTaskGroup { group in
            for listing in self.listings {
                group.addTask {
                    await self.load(listing.provider)
                }
            }
        }
    }

    /// Loads one list, as after its key changed.
    internal func load(_ provider: ProviderID) async -> Void {
        let number = self.loads[provider, default: 0] + 1
        self.loads[provider] = number
        self.results[provider] = nil
        for listing in self.listings where listing.provider == provider {
            let result: Result<[ModelInfo], AIError>
            do {
                result = .success(try await listing.models())
            }
            catch {
                result = .failure(error)
            }
            if self.loads[provider] == number {
                self.results[provider] = result
            }
        }
    }

    internal func isMissingKey(_ provider: ProviderID) -> Bool {
        return self.results[provider] == .failure(.missingAPIKey)
    }

    internal func models(of provider: ProviderID) -> [ModelInfo] {
        guard case .success(let models) = self.results[provider] else {
            return []
        }
        return models
    }

    /// The model of a choice; nil while its list isn't there or doesn't have it.
    internal func model(of choice: ModelChoice) -> ModelInfo? {
        return self.models(of: choice.provider).first { $0.id == choice.model }
    }

    /// The model a provider starts with: its default one, or the first when the list doesn't have that.
    internal func standardChoice(for provider: ProviderID) -> ModelChoice {
        let standard = self.listings.first { $0.provider == provider }.map(\.defaultModel) ?? ""
        let models = self.models(of: provider)
        let model = models.contains { $0.id == standard } == true ? standard : models.first?.id ?? standard
        return ModelChoice(provider: provider, model: model)
    }

    /// A choice that works with what the lists have: a model that is gone gives way to the provider's standard one, and an effort the model
    /// doesn't accept to none. A provider without a key gives way to one that has models. Without a list, as when offline, a choice stays.
    internal func adjusted(_ choice: ModelChoice) -> ModelChoice {
        if self.isMissingKey(choice.provider) == true, let other = ProviderID.allCases.first(where: { self.models(of: $0).isEmpty == false }) {
            return self.standardChoice(for: other)
        }
        guard self.models(of: choice.provider).isEmpty == false else {
            return choice
        }
        guard let model = self.model(of: choice) else {
            return self.standardChoice(for: choice.provider)
        }
        let isAccepted = choice.effort.map(model.efforts.contains) != false
        return isAccepted == true ? choice : ModelChoice(provider: choice.provider, model: choice.model)
    }
}
