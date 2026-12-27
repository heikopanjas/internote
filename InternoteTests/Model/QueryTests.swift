import Foundation
import Testing

@testable import Internote

struct QueryTests {
    /// A query with every operator written out in parentheses, to see how it was read.
    static func description(_ query: Query) -> String {
        switch query {
            case .context(let name):
                return "@\(name)"
            case .tag(let name):
                return "#\(name)"
            case .word(let word):
                return word
            case .phrase(let phrase):
                return "'\(phrase)'"
            case .not(let query):
                return "!\(Self.description(query))"
            case .and(let queries):
                return "(\(queries.map(Self.description).joined(separator: " & ")))"
            case .or(let queries):
                return "(\(queries.map(Self.description).joined(separator: " | ")))"
        }
    }

    @Test(arguments: [
        // Terms.
        ("milk", "milk"), ("@Home", "@Home"), ("#shopping", "#shopping"), ("\"oat milk\"", "'oat milk'"), ("„Hafer Milch“", "'Hafer Milch'"), ("«a b»", "'a b'"),
        ("@zu-Hause", "@zu_Hause"), ("#Käse_2", "#Käse_2"), ("don't", "don't"), ("a@b.de", "a@b.de"), ("C#", "C#"), ("#2026", "#2026"),
        // Side by side means and.
        ("milk bread", "(milk & bread)"), ("@Home #shopping milk", "(@Home & #shopping & milk)"), ("milk AND bread", "(milk & bread)"), ("a AND b c", "(a & b & c)"),
        ("@Home#shopping", "(@Home & #shopping)"), ("a\"b c\"d", "(a & 'b c' & d)"),
        // NOT before AND before OR.
        ("a OR b AND c", "(a | (b & c))"), ("a b OR c d", "((a & b) | (c & d))"), ("a OR b OR c", "(a | b | c)"), ("NOT a b", "(!a & b)"), ("a NOT b", "(a & !b)"),
        ("a AND NOT b OR c", "((a & !b) | c)"), ("NOT NOT a", "a"), ("NOT NOT NOT a", "!a"),
        // Parentheses.
        ("(a)", "a"), ("((a b))", "(a & b)"), ("(a OR b) c", "((a | b) & c)"), ("NOT (a OR b)", "!(a | b)"), ("a(b)c", "(a & b & c)"),
        ("@Home AND (#shopping OR milk) NOT \"oat milk\"", "(@Home & (#shopping | milk) & !'oat milk')"),
        // Operators work in capitals or not, and quotes make them words.
        ("@Home and (#shopping or milk) not \"oat milk\"", "(@Home & (#shopping | milk) & !'oat milk')"), ("this And that oR Not a", "((this & that) | !a)"),
        ("this \"and\" that", "(this & 'and' & that)"), ("android order nothing", "(android & order & nothing)"), ("a \"AND\" b", "(a & 'AND' & b)"), ("ANDY", "ANDY"),
        // Signs no note can be searched for.
        ("a & b", "(a & b)"), ("- milk", "milk"), ("a \"...\" b", "(a & b)")
    ])
    func queriesAreRead(text: String, expected: String) throws {
        #expect(try Query(text).map(Self.description) == expected)
    }

    @Test(arguments: ["", "  \n\t", "&", "\"\"", "\"!?\""])
    func nothingToSearchForIsNoQuery(text: String) throws {
        #expect(try Query(text) == nil)
    }

    @Test(arguments: [
        ("AND a", QueryError.Reason.missingTerm, "AND"), ("a OR OR b", .missingTerm, "OR"), ("()", .missingTerm, ")"), ("(a OR) b", .missingTerm, ")"),
        ("a NOT AND b", .missingTerm, "AND"),
        ("a) b", .missingOpeningParenthesis, ")"), ("(a))", .missingOpeningParenthesis, ")"), ("@ home", .missingName, "@"), ("a (#)", .missingName, "#")
    ])
    func mistakesSayWhereTheyAre(text: String, reason: QueryError.Reason, place: String) {
        let error = #expect(throws: QueryError.self) { try Query(text) }
        #expect(error?.reason == reason)
        #expect(error?.isUnfinished == false)
        #expect(error.map { (text as NSString).substring(with: $0.range) } == place)
        #expect(error?.message.isEmpty == false)
    }

    @Test(arguments: [
        ("a AND", QueryError.Reason.missingTerm, ""), ("a OR ", .missingTerm, ""), ("NOT", .missingTerm, ""), ("(", .missingTerm, ""), ("a (b OR c", .missingClosingParenthesis, "("),
        ("Käse \"oat mi", .missingQuote, "\"oat mi"), ("milk @", .missingName, "@"), ("milk #", .missingName, "#")
    ])
    func anUnfinishedQueryIsNoMistakeYet(text: String, reason: QueryError.Reason, place: String) {
        let error = #expect(throws: QueryError.self) { try Query(text) }
        #expect(error?.reason == reason)
        #expect(error?.isUnfinished == true)
        #expect(error.map { (text as NSString).substring(with: $0.range) } == place)
        #expect(error?.message.isEmpty == false)
    }

    @Test func parenthesesHaveALimit() throws {
        func nested(_ depth: Int) -> String {
            return String(repeating: "(", count: depth) + "a" + String(repeating: ")", count: depth)
        }
        #expect(try Query(nested(50)) == .word("a"))
        let error = #expect(throws: QueryError.self) { try Query(nested(100_000)) }
        #expect(error?.reason == .tooManyParentheses)
        #expect(error?.message.isEmpty == false)
        // Many operators in a row are no problem.
        #expect(try Query(String(repeating: "NOT ", count: 100_000) + "a") == .word("a"))
    }

    /// While a correct query is typed, no beginning of it is a mistake.
    @Test(arguments: ["@Home AND (#shopping OR milk) NOT \"oat milk\"", "NOT (a OR (b c)) @x", "@Home and (#shopping or milk) not \"oat milk\""])
    func typingAQueryNeverComplains(text: String) {
        for end in text.indices {
            do {
                _ = try Query(String(text[..<end]))
            }
            catch {
                #expect(error.isUnfinished == true, "\(text[..<end])")
            }
        }
    }

    /// What is found while a query is typed: its finished part.
    @Test(arguments: [
        ("milk A", "milk"), ("milk AN", "milk"), ("milk AND", "milk"), ("milk AND NOT (", "milk"), ("milk O", "milk"), ("milk NO", "milk"),
        ("(milk OR (oat", "(milk OR oat)"), ("(milk OR (", "milk"), ("milk \"oat dr", "milk"), ("milk #", "milk"), ("milk A ", "milk A"), ("milk an", "milk"), ("milk an ", "milk an"),
        ("milk and not (", "milk"), ("milk n", "milk"), ("milk ant", "milk ant")
    ])
    func theFinishedPartOfAnUnfinishedQueryCounts(text: String, part: String) throws {
        #expect(try Query.whileTyping(text) == Query(part))
    }

    @Test func withoutAFinishedPartThereIsNothingToSearchFor() throws {
        for text in ["", "(", "NOT (", "@", "\"milk", String(repeating: "NOT ", count: 100_000)] {
            #expect(try Query.whileTyping(text) == nil)
        }
        #expect(throws: QueryError.self) { try Query.whileTyping("milk) AND") }
    }
}
