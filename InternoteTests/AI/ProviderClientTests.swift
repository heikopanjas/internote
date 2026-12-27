import Foundation
import Security
import Testing

@testable import Internote

struct ProviderClientTests {
    let keychain = SecItemFake()

    init() {
        self.keychain.copyStatus = errSecSuccess
        self.keychain.copyResult = Data("sk-ant-api03-key".utf8) as CFData
    }

    func client(_ http: HTTPClientStub, _ provider: ProviderID = .claude) -> ProviderClient {
        let api: any ModelAPI = provider == .claude ? ClaudeAPI() : OpenAIAPI()
        return ProviderClient(api: api, keychain: KeychainStore(api: self.keychain.api, configuration: provider.keychain), http: http)
    }

    @Test func modelsAreListedWithTheStoredKey() async throws {
        let http = HTTPClientStub(.response(ClaudeAPITests.list))
        let client = self.client(http)
        #expect(client.provider == .claude)
        #expect(client.defaultModel == "claude-sonnet-5-6")
        #expect(try await client.models().count == 3)
        #expect(http.requests.map { $0.value(forHTTPHeaderField: "x-api-key") } == ["sk-ant-api03-key"])
        #expect(self.keychain.copyQueries.first?[kSecAttrAccount as String] as? String == "claude-api-key")
    }

    @Test func eachProviderHasItsKey() async throws {
        let http = HTTPClientStub(.response("{\"data\": []}"))
        #expect(try await self.client(http, .openAI).models().isEmpty == true)
        #expect(self.keychain.copyQueries.first?[kSecAttrAccount as String] as? String == "openai-api-key")
    }

    @Test func withoutAUsableKeyNothingIsSent() async {
        let http = HTTPClientStub(.response("{\"data\": []}"))
        self.keychain.copyResult = Data("sk-ant-oat01-token".utf8) as CFData
        await #expect(throws: AIError.subscriptionTokenNotSupported) { try await self.client(http).models() }
        self.keychain.copyResult = Data() as CFData
        await #expect(throws: AIError.missingAPIKey) { try await self.client(http).models() }
        self.keychain.copyStatus = errSecItemNotFound
        await #expect(throws: AIError.missingAPIKey) { try await self.client(http).models() }
        self.keychain.copyStatus = errSecInteractionNotAllowed
        await #expect(throws: AIError.keychainUnavailable) { try await self.client(http).models() }
        #expect(http.requests.isEmpty == true)
    }

    static let failures: [(HTTPClientStub.Reply, AIError)] = [
        (.failure, .networkUnavailable), (.notHTTP, .unusableResponse), (.response("{}"), .unusableResponse), (.response("", status: 401), .rejectedAPIKey),
        (.response("", status: 429, headers: ["retry-after": "7"]), .rateLimited(retryAfter: 7))
    ]

    @Test(arguments: Self.failures)
    func failuresAreExplained(reply: HTTPClientStub.Reply, error: AIError) async {
        await #expect(throws: error) { try await self.client(HTTPClientStub(reply)).models() }
    }
}
