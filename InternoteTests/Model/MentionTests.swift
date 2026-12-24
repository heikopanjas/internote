import Foundation
import Testing

@testable import Internote

struct MentionTests {
    @Test func theUnfinishedMentionEndsAtTheCaret() {
        let text = "Ä 🎂 @Bü und #" as NSString
        let end = text.range(of: "@Bü").upperBound
        #expect(Mention.unfinished(in: text, caret: end) == Mention.Typed(kind: .context, name: "Bü", range: text.range(of: "@Bü")))
        #expect(Mention.unfinished(in: text, caret: text.length) == Mention.Typed(kind: .tag, name: "", range: NSRange(location: text.length - 1, length: 1)))
        // Only what is before the caret counts; not away from a name, and not in an address.
        #expect(Mention.unfinished(in: text, caret: end - 1)?.name == "B")
        #expect(Mention.unfinished(in: text, caret: end + 2) == nil)
        #expect(Mention.unfinished(in: "a@b", caret: 3) == nil)
        #expect(Mention.unfinished(in: "@\nb", caret: 2) == nil)
        #expect(Mention.unfinished(in: "", caret: 0) == nil)
    }

    @Test(arguments: [("Büro", "Büro"), ("non-vegan-", "non-vegan"), ("a_b_", "a_b"), ("q4", "q4"), ("123", nil), ("", nil), ("--", nil)])
    func finishedMentionsHaveAValidName(typed: String, name: String?) {
        let range = NSRange(location: 3, length: typed.utf16.count + 1)
        let finished = Mention.finished(Mention.Typed(kind: .tag, name: typed, range: range))
        #expect(finished?.name == name)
        #expect(finished?.range == name.map { NSRange(location: 3, length: $0.utf16.count + 1) })
    }

    @Test(arguments: [
        ("", true), ("Milch ", true), ("Milch (", true), ("- [ ] ", true), ("* TODO ", true), ("a = b ", true), ("=code= ", true), ("[[x][y]] ", true),
        ("#+begin_src c\nx\n#+end_src\n", true), ("#+TITLE: x\n", true),
        // An address, a priority, a keyword, a comment, a fixed-width line, a table, code, a link, and blocks.
        ("a", false), ("* [", false), ("#+TITLE: ", false), ("# ", false), (": ", false), ("| ", false), ("Der =git ", false), ("~", false), ("[[", false),
        ("[[id:x y ", false), ("[[file:a.org][", false), ("[[file:a.org][see ", false), ("[[x][y]] [[z][", false), ("[1] ", true), ("#+begin_src c\n", false),
        ("Text\n  #+BEGIN_EXAMPLE\nx\n", false)
    ])
    func signsStartAMentionOnlyInOrdinaryText(before: String, canStart: Bool) {
        #expect(Mention.canStart(in: (before + "#") as NSString, at: before.utf16.count) == canStart)
    }

    @Test func keysIgnoreCaseCompositionAndHyphens() {
        #expect(Mention.key("Garden-Work") == Mention.key("garden_work"))
        #expect(Mention.key("BU\u{308}RO") == Mention.key("büro"))
        #expect(Mention.unique(["Büro", "a", "BÜRO", "A"]) == ["Büro", "a"])
    }

    @Test func namesAreWhatAMentionCanHold() {
        #expect(["Garden_Work", "Garden-Work", "q4"].allSatisfy(Mention.isName) == true)
        #expect(["Garden Work", "123", "", "a.b", "a-", "a_"].contains(where: Mention.isName) == false)
    }

    @Test func contextsAreOrgTagsWithASign() {
        let context = Mention(kind: .context, name: "Garden-Work")
        #expect(context.orgTag == "@Garden_Work")
        #expect(Mention(orgTag: "@Garden_Work") == context)
        #expect(Mention(orgTag: "non-vegan") == Mention(kind: .tag, name: "non_vegan"))
        #expect(Mention(orgTag: "@") == Mention(kind: .tag, name: "@"))
        #expect(context.isSame(as: Mention(kind: .context, name: "GARDEN_work")) == true)
        #expect(context.isSame(as: Mention(kind: .tag, name: "Garden_Work")) == false)
    }
}
