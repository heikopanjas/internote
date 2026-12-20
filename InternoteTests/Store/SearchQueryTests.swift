import Testing

@testable import Internote

struct SearchQueryTests {
    @Test(arguments: [
        ("kartof", "\"kartof\"*"), ("  milk  bread ", "\"milk\"* \"bread\"*"), ("say \"hi\"", "\"say\"* \"\"\"hi\"\"\"*"), ("AND OR", "\"AND\"* \"OR\"*")
    ])
    func termsAreQuotedPrefixes(text: String, expression: String) {
        #expect(SearchQuery.matchExpression(text) == expression)
    }

    @Test func blankTextHasNoExpression() {
        #expect(SearchQuery.matchExpression(" \n\t") == nil)
    }
}
