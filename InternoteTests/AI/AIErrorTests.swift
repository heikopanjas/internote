import Testing

@testable import Internote

struct AIErrorTests {
    static let errors: [AIError] = [
        .missingAPIKey, .subscriptionTokenNotSupported, .rejectedAPIKey, .notAllowed, .keychainUnavailable, .usageLimitReached, .rateLimited(retryAfter: nil), .rateLimited(retryAfter: 9),
        .temporarilyUnavailable, .networkUnavailable, .requestFailed, .unusableResponse, .modelUnavailable, .tooLong, .refused, .answerCutOff, .interrupted, .stopped,
        .tooManyLinks
    ]

    @Test func everyErrorHasAMessageOfItsOwn() {
        let messages = Self.errors.map { $0.message(for: .openAI) }
        #expect(Set(messages).count == Self.errors.count)
        // All but the one about Claude subscriptions name the provider.
        #expect(messages.count { $0.contains("OpenAI") } == Self.errors.count - 1)
        #expect(AIError.rateLimited(retryAfter: 9).message(for: .claude) == "Claude gets too many requests. Try again in 9 seconds.")
    }

    @Test(arguments: [
        (401, AIError.rejectedAPIKey), (402, .usageLimitReached), (403, .notAllowed), (408, .temporarilyUnavailable), (429, .rateLimited(retryAfter: nil)), (500, .temporarilyUnavailable),
        (529, .temporarilyUnavailable), (400, .requestFailed), (404, .modelUnavailable), (413, .tooLong)
    ])
    func theStatusDecides(status: Int, error: AIError) {
        // Only whole seconds count.
        for retryAfter in [nil, "inf", "Wed, 21 Oct 2026 07:28:00 GMT"] {
            #expect(AIError(status: status, retryAfter: retryAfter) == error)
        }
    }

    @Test func effortsHaveNames() {
        #expect(ReasoningEffort.allCases.map(\.displayName) == ["None", "Low", "Medium", "High", "Extra High", "Maximum"])
        #expect(ReasoningEffort.allCases.map(\.rawValue) == ["none", "low", "medium", "high", "xhigh", "max"])
    }
}
