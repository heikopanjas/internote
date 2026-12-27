import AppKit
import Testing

@testable import Internote

/// The caret and the selection are written into the source as `|`.
@MainActor
struct HiddenTextTests {
    let styler = NoteStyler(settings: .standard)

    /// The styled text without the bars, and the range between them.
    func parse(_ marked: String) -> (text: HiddenText, range: NSRange) {
        let parts = marked.components(separatedBy: "|").map { ($0 as NSString).length }
        let text = NSMutableAttributedString(string: marked.replacing("|", with: ""))
        self.styler.style(text)
        return (HiddenText(text: text), NSRange(location: parts[0], length: parts.count > 2 ? parts[1] : 0))
    }

    @Test(arguments: [
        ("|* Kopf\n", "* |Kopf\n"), ("*| Kopf\n", "* |Kopf\n"), ("** K|opf\n", "** K|opf\n"), ("Ein /|kursiv/\n", "Ein |/kursiv/\n"),
        ("Ein /kursiv|/\n", "Ein /kursiv/|\n"), ("|/kursiv/\n", "|/kursiv/\n"), ("- [| ] Milch\n", "- [ ]| Milch\n"), ("- |[ ] Milch\n", "|- [ ] Milch\n"),
        ("1. |[ ] Milch\n", "1. |[ ] Milch\n"),
        ("[[https://a.de]|[Link]]\n", "|[[https://a.de][Link]]\n"), ("[[https://a.de][Link|]]\n", "[[https://a.de][Link]]|\n"),
        ("[[id:a][b]]|[[id:c][d]]\n", "[[id:a][b]]|[[id:c][d]]\n"), ("* |/Kopf/\n", "* |/Kopf/\n"), ("|*\n", "|*\n"), ("", "")
    ])
    func theCaretHasOnePlaceInHiddenMarkup(marked: String, expected: String) {
        let (text, range) = self.parse(marked)
        #expect(text.caret(at: range.location) == self.parse(expected).range.location)
    }

    @Test(arguments: [
        ("/kursiv/|\n", "e", "/kursiv|/\n"), ("/kursiv/|\n", "7", "/kursiv|/\n"), ("/kursiv/|\n", " ", "/kursiv/|\n"), ("/kursiv/|\n", ".", "/kursiv/|\n"),
        ("Ein |/kursiv/\n", "x", "Ein /|kursiv/\n"), ("Ein |/kursiv/\n", "(", "Ein |/kursiv/\n"), ("/*b*/|\n", "x", "/*b*|/\n"),
        ("[[id:a][Link]]|\n", "x", "[[id:a][Link]]|\n"), ("/[[id:a][Link]]/|\n", "x", "/[[id:a][Link]]|/\n"), ("* |Kopf\n", "\n", "|* Kopf\n"),
        ("|- [ ] Milch\n", "x", "- [ ] |Milch\n"), ("|- [ ] Milch\n", " ", "|- [ ] Milch\n"), ("|- [ ] Milch\n", "\n", "|- [ ] Milch\n"),
        ("* |Kopf\n", "x", "* |Kopf\n"), ("Text|\n", "x", "Text|\n"), ("/kursiv/|\n", "", "/kursiv/|\n")
    ])
    func lettersGoIntoEmphasisAndTheRestStaysOutside(marked: String, typed: String, expected: String) {
        let (text, range) = self.parse(marked)
        #expect(text.insertion(of: typed, at: range.location) == self.parse(expected).range.location)
    }

    @Test(arguments: [
        // All of the marked text takes its markup along, and part of it doesn't.
        ("Ein /|kursiv|/ Wort\n", "", "Ein | Wort\n"), ("Ein |/kursiv/| Wort\n", "", "Ein | Wort\n"), ("/kur|siv|/\n", "", "/kur|/\n"),
        ("|Ein /kur|siv/\n", "", "|/siv/\n"), ("/kur|siv/ Wort|\n", "", "/kur/|\n"), ("/\"*|b|*\"/ c\n", "", "/\"|\"/ c\n"), ("/a *|b|* c/\n", "", "/a | c/\n"),
        ("[[id:a][|Link|]] x\n", "", "| x\n"), ("[[id:a][Li|nk|]]\n", "", "[[id:a][Li|]]\n"), ("[[|id:a|]] x\n", "", "| x\n"),
        // Text that replaces the marked text stays marked.
        ("Ein /|kursiv|/ Wort\n", "x", "Ein /x|/ Wort\n"), ("|Ein /kursiv| x/\n", "y", "y|/ x/\n"), ("|Ein /kursiv/|\n", "x", "x|\n"),
        // A heading's stars go with its line or when it joins another one.
        ("* |Kopf\n|Text\n", "", "|Text\n"), ("* |Kopf|\n", "", "* |\n"), ("Text|\n|* Kopf\n", "", "Text|Kopf\n"), ("Text|\r\n|* Kopf\r\n", "", "Text|Kopf\r\n"),
        ("|Text\n|* Kopf\n", "", "|* Kopf\n"), ("* |Eins\n|* Zwei\n", "", "* |Zwei\n"), ("* Eins|\n|* Zwei\n", "", "* Eins|Zwei\n"),
        ("Te|xt\n* Ko|pf\n", "", "Te|pf\n"), ("|Text\n* Ko|pf\n", "x", "x|pf\n"), ("|Text\n|* Kopf\n", "x\n", "x\n|* Kopf\n"),
        // A checkbox goes as one.
        ("- |[| ] Milch\n", "", "| Milch\n"), ("1. |[| ] Milch\n", "", "1. | Milch\n"), ("|  |- [ ] Milch\n", "", "|- [ ] Milch\n"),
        ("Brot|\n|- [ ] Milch\n", "", "Brot|Milch\n"), ("|Brot\n|- [ ] Milch\n", "", "|- [ ] Milch\n"), ("|Brot\n|- [ ] Milch\n", "x", "x|Milch\n"),
        ("- [ ] |Ei\n|- [X] Milch\n", "", "- [ ] |Milch\n"), ("* |Kopf\n|- [ ] Milch\n", "", "|- [ ] Milch\n"), ("- [ ]| Mil|ch\n", "", "- [ ]|ch\n"), ("Te|x|t\n", "yz", "Teyz|t\n"),
        ("/ä😀|ö|/\n", "", "/ä😀|/\n")
    ])
    func changesKeepMarkupWhole(marked: String, replacement: String, expected: String) {
        let (text, range) = self.parse(marked)
        let edit = text.edit(range, with: replacement)
        let result = NSMutableString(string: text.text.string)
        result.replaceCharacters(in: edit.range, with: edit.replacement)
        result.insert("|", at: edit.caret)
        #expect(result as String == expected)
    }

    @Test(arguments: [
        ("Ein /|kursiv|/ Wort\n", "/kursiv/"), ("Ein /k|ursiv|/ Wort\n", "ursiv"), ("|Ein /kursiv/ W|ort\n", "Ein /kursiv/ W"), ("|Ein /kur|siv/\n", "Ein kur"),
        ("* |Kopf|\n", "Kopf"), ("* |Kopf\n|x", "* Kopf\n"), ("|a\n* Ko|pf\n", "a\n* Ko"), ("|a\n|* Kopf\n", "a\n"), ("[[id:a][|Link|]]\n", "[[id:a][Link]]"),
        ("- |[ ] Mi|lch\n", "- [ ] Mi"), ("|a\n|- [ ] b\n", "a\n"), ("- [ ]| Mi|lch\n", " Mi"), ("T|ex|t\n", "ex"), ("[[id:a][Li|nk]] x|\n", "nk x")
    ])
    func copiesTheMarkupOfWhatIsSelectedWhole(marked: String, expected: String) {
        let (text, range) = self.parse(marked)
        #expect(text.source(of: range) == expected)
    }

    @Test(arguments: [
        ("a|b", 0, 1, 1, 2), ("|", 0, 0, 0, 0), ("* |K\n", 0, 0, 2, 3), ("a /b/| c", 3, 4, 5, 6), ("a\r\n|b", 1, 3, 3, 4), ("a|\r\nb", 0, 1, 1, 3), ("😀|x", 0, 2, 2, 3)
    ])
    func charactersNextToALocation(marked: String, start: Int, end: Int, nextStart: Int, nextEnd: Int) {
        let (text, range) = self.parse(marked)
        let before = text.character(before: range.location)
        let after = text.character(after: range.location)
        #expect(before == NSRange(location: start, length: end - start))
        #expect(after == NSRange(location: nextStart, length: nextEnd - nextStart))
    }

    @Test(arguments: [
        ("- [ ] |Milch\n", "- [ ] "), ("1. [ ] |Milch\n", "[ ] "), ("- |Milch\n", "- "), ("  + |Milch\n", "+ "), ("- [ ]| Milch\n", nil), ("- M|ilch\n", nil), ("1. |Milch\n", nil),
        ("a |b\n", nil), (" |b\n", nil)
    ])
    func listMarkupBeforeTheCaret(marked: String, expected: String?) {
        let (text, range) = self.parse(marked)
        let found: String? = text.listMarkup(before: range.location).map { text.text.mutableString.substring(with: $0) }
        #expect(found == expected)
    }

    @Test func aPieceWithoutItsOtherOneStays() {
        let text = NSMutableAttributedString(string: "/ab")
        text.addAttribute(NoteStyler.hiddenMarkerAttribute, value: HiddenMarkup(kind: .emphasis), range: NSRange(location: 0, length: 1))
        let hidden = HiddenText(text: text)
        #expect(hidden.edit(NSRange(location: 1, length: 2), with: "") == HiddenText.Edit(range: NSRange(location: 1, length: 2), replacement: "", caret: 1))
        #expect(hidden.source(of: NSRange(location: 1, length: 2)) == "ab")
    }
}
