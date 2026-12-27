import Testing

@testable import Internote

@MainActor
struct ModelCatalogTests {
    static let opus = ModelInfo(id: "opus", name: "Opus", efforts: [.low, .high])
    static let standard = ModelInfo(id: "standard", name: "Standard", efforts: [])

    @Test func everyProviderHasAResultOfItsOwn() async {
        let catalog = ModelCatalog(listings: [ModelListingStub(.claude, .success([Self.opus])), ModelListingStub(.openAI, .failure(.missingAPIKey))])
        #expect(catalog.results.isEmpty == true)
        await catalog.load()
        #expect(catalog.results == [.claude: .success([Self.opus]), .openAI: .failure(.missingAPIKey)])
        #expect(catalog.models(of: .claude) == [Self.opus])
        #expect(catalog.models(of: .openAI).isEmpty == true)
        #expect(catalog.model(of: ModelChoice(provider: .claude, model: "opus")) == Self.opus)
        #expect(catalog.model(of: ModelChoice(provider: .openAI, model: "opus")) == nil)
    }

    /// As when a wrong key is corrected while the list for it is still on its way.
    @Test func onlyTheLatestLoadCounts() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let listing = ModelListingStub(.claude, .failure(.rejectedAPIKey), .success([Self.opus])) { number in
            if number == 1 {
                for await _ in gate {}
            }
        }
        let catalog = ModelCatalog(listings: [listing])
        let first = Task { await catalog.load(.claude) }
        while catalog.results.isEmpty == true {
            await Task.yield()
            await catalog.load(.claude)
        }
        #expect(catalog.models(of: .claude) == [Self.opus])
        open.finish()
        await first.value
        #expect(catalog.models(of: .claude) == [Self.opus])
    }

    @Test func aProviderStartsWithItsStandardModel() async {
        let catalog = ModelCatalog(listings: [
            ModelListingStub(.claude, .success([Self.opus, Self.standard])), ModelListingStub(.openAI, .success([Self.opus]))
        ])
        // Before its list is there, too.
        #expect(catalog.standardChoice(for: .openAI) == ModelChoice(provider: .openAI, model: "standard"))
        await catalog.load()
        #expect(catalog.standardChoice(for: .claude) == ModelChoice(provider: .claude, model: "standard"))
        #expect(catalog.standardChoice(for: .openAI) == ModelChoice(provider: .openAI, model: "opus"))
        #expect(ModelCatalog(listings: []).standardChoice(for: .claude).model == "")
        #expect(ModelChoice.standard == ModelChoice(provider: .claude, model: "claude-sonnet-5-6"))
    }

    @Test func aChoiceTheListDoesntHaveGivesWay() async {
        let catalog = ModelCatalog(listings: [ModelListingStub(.claude, .success([Self.opus, Self.standard])), ModelListingStub(.openAI, .failure(.networkUnavailable))])
        let gone = ModelChoice(provider: .claude, model: "gone", effort: .low)
        #expect(catalog.adjusted(gone) == gone)
        await catalog.load()
        #expect(catalog.adjusted(gone) == ModelChoice(provider: .claude, model: "standard"))
        let accepted = ModelChoice(provider: .claude, model: "opus", effort: .high)
        #expect(catalog.adjusted(accepted) == accepted)
        #expect(catalog.adjusted(ModelChoice(provider: .claude, model: "opus", effort: .maximum)) == ModelChoice(provider: .claude, model: "opus"))
        #expect(catalog.adjusted(ModelChoice(provider: .claude, model: "opus")) == ModelChoice(provider: .claude, model: "opus"))
        let onlyClaude = ModelCatalog(listings: [ModelListingStub(.claude, .success([Self.standard])), ModelListingStub(.openAI, .failure(.missingAPIKey))])
        await onlyClaude.load()
        #expect(onlyClaude.isMissingKey(.openAI) == true)
        #expect(onlyClaude.adjusted(ModelChoice(provider: .openAI, model: "gone")) == ModelChoice(provider: .claude, model: "standard"))
        // Offline nothing changes.
        #expect(catalog.adjusted(ModelChoice(provider: .openAI, model: "gone")) == ModelChoice(provider: .openAI, model: "gone"))
    }
}
