import Testing

@testable import Internote

struct APIKeyFormatTests {
    @Test func pastedKeysLoseTheirWhiteSpace() {
        #expect(APIKeyFormat.normalized("  sk-ant-api03-abc\n") == "sk-ant-api03-abc")
    }

    @Test(arguments: [("sk-ant-api03-wxyz1234", "•••• 1234"), ("abcd1234", "••••"), ("", "••••")])
    func aKeyShowsAtMostItsEnd(key: String, masked: String) {
        #expect(APIKeyFormat.masked(key) == masked)
    }
}
