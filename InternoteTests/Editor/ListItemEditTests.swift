import AppKit
import Testing

@testable import Internote

struct ListItemEditTests {
    /// `|` is the caret, or both ends of the selection. Nil when nothing changes.
    func toggle(_ kind: ListItemEdit.Kind, _ marked: String) -> String? {
        let parts = marked.components(separatedBy: "|")
        let start = (parts[0] as NSString).length
        let selection = NSRange(location: start, length: parts.count > 2 ? (parts[1] as NSString).length : 0)
        let text = parts.joined() as NSString
        guard let change = ListItemEdit(text: text).toggle(kind, in: selection) else {
            return nil
        }
        let result = NSMutableString(string: text.replacingCharacters(in: change.range, with: change.replacement))
        result.insert("|", at: change.selection.upperBound)
        if change.selection.length > 0 {
            result.insert("|", at: change.selection.location)
        }
        return result as String
    }

    @Test(arguments: [
        // Each kind of line, in the order of the plan.
        ("|", "- |", "- [ ] |"), ("Mi|lch", "- Mi|lch", "- [ ] Mi|lch"), ("- Mi|lch", "Mi|lch", "- [ ] Mi|lch"), ("1. Mi|lch", "Mi|lch", "1. [ ] Mi|lch"),
        ("- [ ] Mi|lch", "- Mi|lch", "Mi|lch"), ("2) [X] Mi|lch", "2) Mi|lch", "Mi|lch"), ("- [-] Mi|lch", "- Mi|lch", "Mi|lch"),
        // Places of the caret and of the line.
        ("|Milch", "- |Milch", "- [ ] |Milch"), ("a\nMilch|\nb", "a\n- Milch|\nb", "a\n- [ ] Milch|\nb"), ("-| Milch", "|Milch", "- [ ] |Milch"),
        ("a\n|", "a\n- |", "a\n- [ ] |"), ("a\n|\nb", "a\n- |\nb", "a\n- [ ] |\nb"), ("a|\r\nb", "- a|\r\nb", "- [ ] a|\r\nb"), ("  |", "  - |", "  - [ ] |"),
        (" |  a", " |  - a", " |  - [ ] a"),
        // Indentation, other bullets, counters, and items without text.
        ("- a\n  - b|", "- a\n  b|", "- a\n  - [ ] b|"), ("  * b|", "  b|", "  * [ ] b|"), ("+ b|", "b|", "+ [ ] b|"), ("5. [@5] b|", "b|", "5. [@5] [ ] b|"),
        ("- |", "|", "- [ ] |"), ("-|", "|", "- [ ] |"), ("- [ ]|", "- |", "|")
    ])
    func aLineBecomesAnItemOrACheckbox(line: String, item: String, checkbox: String) {
        #expect(self.toggle(.item, line) == item)
        #expect(self.toggle(.checkbox, line) == checkbox)
    }

    @Test(arguments: [
        ("|a\nb\n\nc|", "|- a\n- b\n\n- c|", "|- [ ] a\n- [ ] b\n\n- [ ] c|"),
        // Together: they only go back to text when all of them are items.
        ("- |a\nb|", "- |a\n- b|", "- [ ] |a\n- [ ] b|"), ("- |a\n- b|", "|a\nb|", "- [ ] |a\n- [ ] b|"), ("- [ ] |a\n- b|", "- |a\n- b|", "- [ ] |a\n- [ ] b|"),
        ("- [X] |a\n- [ ] b|", "- |a\n- b|", "|a\nb|"),
        // The line the selection ends in front of stays, and so do headings.
        ("|a\n|b", "|- a\n|b", "|- [ ] a\n|b"), ("|a\n* K\nb|", "|- a\n* K\n- b|", "|- [ ] a\n* K\n- [ ] b|")
    ])
    func selectedLinesChangeTogether(lines: String, items: String, checkboxes: String) {
        // A selection that starts at the start of a line starts after its new markup.
        let moved = { (text: String, markup: String) in text.hasPrefix("|\(markup)") == true ? "\(markup)|" + text.dropFirst(markup.count + 1) : text }
        #expect(self.toggle(.item, lines) == moved(items, "- "))
        #expect(self.toggle(.checkbox, lines) == moved(checkboxes, "- [ ] "))
    }

    @Test(arguments: [
        "* Ko|pf", "#+TITLE: x|", "# x|", ": x|", ":ID: x|", "#+BEGIN_SRC\nx|\n#+END_SRC", "#+BEGIN_SRC\n|\n#+END_SRC", "#+BEGIN_SRC\nx\n#+END_SRC|", "|\n\n|",
        "|* A\n* B|"
    ])
    func linesOrgReadsAsSomethingElseStay(text: String) {
        for kind in ListItemEdit.Kind.allCases {
            #expect(self.toggle(kind, text) == nil)
            // Tables have the sign for the caret themselves.
            #expect(ListItemEdit(text: "| a | b |").toggle(kind, in: NSRange(location: 3, length: 0)) == nil)
        }
    }

    /// Without its bullet org would read the line as a heading or a comment.
    @Test func noItemTurnsIntoSomethingElse() {
        #expect(self.toggle(.item, "- * a|") == nil)
        #expect(self.toggle(.item, "- # a|") == nil)
        #expect(self.toggle(.checkbox, "- [ ] #+x: a|") == nil)
        #expect(self.toggle(.checkbox, "- * a|") == "- [ ] * a|")
        // Indented, a star is no heading.
        #expect(self.toggle(.item, "  - *a* b|") == "  *a* b|")
        #expect(self.toggle(.item, "- *a* b|") == "*a* b|")
    }

    @Test(arguments: ["Mi|lch", "|a\n b\n\nc|", "ü|", "a\n|"])
    func aKeyPressedTwiceGivesBackTheText(text: String) throws {
        for kind in ListItemEdit.Kind.allCases {
            let once = try #require(self.toggle(kind, text))
            let twice = try #require(self.toggle(kind, once))
            #expect(twice.replacingOccurrences(of: "|", with: "") == text.replacingOccurrences(of: "|", with: ""))
        }
    }

    @Test func theMenuKnowsWhatTheLinesAre() {
        let edit = ListItemEdit(text: "- a\n- [ ] b\n- c\n\nd")
        #expect(edit.isOn(.item, in: NSRange(location: 2, length: 0)) == true)
        #expect(edit.isOn(.checkbox, in: NSRange(location: 10, length: 0)) == true)
        #expect(edit.isOn(.item, in: NSRange(location: 0, length: 14)) == false)
        #expect(edit.isOn(.item, in: NSRange(location: 16, length: 0)) == false)
        #expect(ListItemEdit.Kind.allCases.map(\.displayName) == ["List Item", "Checkbox"])
    }
}
