import Foundation
import Testing

@testable import Internote

struct MentionTests {
    func names(_ text: String) -> [String] {
        return Mention.all(in: text).map { "\($0.kind.rawValue)\($0.name)" }
    }

    @Test(arguments: [
        ("@home", ["@home"]), ("Milch @Garden-Work, #einkauf.", ["@Garden-Work", "#einkauf"]), ("(@Büro) „#bäcker“ [#a_b]", ["@Büro", "#bäcker", "#a_b"]),
        ("@home- #x_ @--", ["@home", "#x"]), ("a\n#zeile\t@tab", ["#zeile", "@tab"]), ("#2026 #q4 @3d", ["#q4", "@3d"]),
        ("a@b.de mail@", []), ("# Kommentar", []), ("#+TITLE: x", []), ("## @", []), ("\(Mention.placeholder)@home", []), ("", [])
    ])
    func findsMentions(text: String, expected: [String]) {
        #expect(self.names(text) == expected)
    }

    @Test func rangesHoldTheSignAndTheName() {
        let text = "Für @Büro!"
        #expect(Mention.all(in: text).map { String(text[$0.range]) } == ["@Büro"])
    }

    @Test func theUnfinishedMentionEndsAtTheCaret() {
        let text = "Ä 🎂 @Bü und #" as NSString
        let end = text.range(of: "@Bü").upperBound
        #expect(Mention.unfinished(in: text, caret: end) == Mention.Unfinished(kind: .context, name: "Bü", range: text.range(of: "@Bü")))
        #expect(Mention.unfinished(in: text, caret: text.length) == Mention.Unfinished(kind: .tag, name: "", range: NSRange(location: text.length - 1, length: 1)))
        // In the middle of a name, away from one, and in an address.
        #expect(Mention.unfinished(in: text, caret: end - 1) == nil)
        #expect(Mention.unfinished(in: text, caret: end + 2) == nil)
        #expect(Mention.unfinished(in: "a@b", caret: 3) == nil)
        #expect(Mention.unfinished(in: "@\nb", caret: 2) == nil)
        #expect(Mention.unfinished(in: "", caret: 0) == nil)
    }

    @Test func keysIgnoreCaseAndComposition() {
        #expect(Mention.key("Garden-Work") == Mention.key("garden-work"))
        #expect(Mention.key("BU\u{308}RO") == Mention.key("büro"))
        #expect(Mention.unique(["Büro", "a", "BÜRO", "A"]) == ["Büro", "a"])
    }

    @Test func namesAreWhatAMentionCanHold() {
        #expect(Mention.isName("Garden-Work") == true)
        #expect(["Garden Work", "123", "", "a.b", "a-"].contains(where: Mention.isName) == false)
    }

    @Test(arguments: [
        ("Buy milk @home #shopping. Do it now!", "Buy milk. Do it now!"), ("Call @Anna about taxes", "Call about taxes"), ("@home: Buy milk", "Buy milk"),
        ("Buy milk (@home, #x)", "Buy milk"), ("Buy milk (@home)", "Buy milk"), ("@home #shopping", "@home #shopping"), ("Plain title", "Plain title"),
        (".emacs @work", ".emacs"), ("🎂 @home", "🎂"), ("Mail a@b.de", "Mail a@b.de")
    ])
    func titlesAreShownWithoutMentions(title: String, shown: String) {
        #expect(Mention.displayTitle(title) == shown)
    }
}
