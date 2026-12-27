import AppKit
import Testing

@testable import Internote

/// The selection, or the caret, is written into the source as `|`.
@MainActor
struct EmphasisEditTests {
    static func parse(_ marked: String) -> (text: NSString, selection: NSRange) {
        let parts = marked.components(separatedBy: "|").map { ($0 as NSString).length }
        return (marked.replacing("|", with: "") as NSString, NSRange(location: parts[0], length: parts.count > 2 ? parts[1] : 0))
    }

    /// Toggles a format and writes the new selection into the result; nil when nothing changes.
    static func toggle(_ format: TextFormat, _ marked: String) -> String? {
        let (text, selection) = Self.parse(marked)
        guard let change = EmphasisEdit(text: text).toggle(format, in: selection) else {
            return nil
        }
        let result = NSMutableString(string: text)
        result.replaceCharacters(in: change.range, with: change.replacement)
        if change.selection.length > 0 {
            result.insert("|", at: change.selection.upperBound)
        }
        result.insert("|", at: change.selection.location)
        return result as String
    }

    @Test(arguments: [
        // The selection, in whole words.
        ("ein |Wort| hier", TextFormat.bold, "ein *|Wort|* hier"), ("ein| Wort |hier", .bold, "ein| *Wort* |hier"), ("ein W|or|t hier", .bold, "ein *W|or|t* hier"),
        ("(|Wort|)", .code, "(~|Wort|~)"), ("|a.b/c|", .bold, "*|a.b/c|*"), ("|😀 ö|", .bold, "*|😀 ö|*"),
        // The word at the caret.
        ("ein Wo|rt hier", .italic, "ein /Wo|rt/ hier"), ("ein Wort| hier", .underline, "ein _Wort|_ hier"), ("ein |Wort hier", .bold, "ein |*Wort* hier"),
        ("Wort|.", .bold, "*Wort|*."), ("/Wo|rt/", .bold, "*/Wo|rt/*"),
        // Off again.
        ("ein *|Wort|* hier", .bold, "ein |Wort| hier"), ("ein *Wo|rt* hier", .bold, "ein Wo|rt hier"), ("*Wort*|", .bold, "Wort|"), ("=|x|=", .code, "|x|"),
        ("*eins |zwei| drei*", .bold, "*eins* |zwei| *drei*"), ("*eins |zwei|*", .bold, "*eins* |zwei|"),
        // A format may reach over a line the source breaks.
        ("eins\nzw|ei", .bold, "eins\n*zw|ei*"), ("*eins\nzw|ei*", .bold, "*eins*\nzw|ei"),
        // Partly formatted becomes formatted as a whole.
        ("|eins *zwei* drei|", .bold, "*|eins zwei drei|*"), ("*eins |zwei* drei|", .bold, "*eins |zwei drei|*")
    ])
    func formatsGoAroundWholeWords(before: String, format: TextFormat, after: String) {
        #expect(Self.toggle(format, before) == after)
    }

    @Test(arguments: [
        ("*|Wort|*", TextFormat.italic, "/*|Wort|*/"), ("*/|Wort|/*", .bold, "/|Wort|/"), ("*/|Wort|/*", .italic, "*|Wort|*"), ("_*/|x|/*_", .bold, "_/|x|/_"),
        ("|a /b/ c|", .bold, "*|a /b/ c|*"), ("|eins, /zwei| drei/", .bold, "*|eins,* /*zwei|* drei/"), ("/a |b/ c|", .bold, "/a *|b*/ *c|*"), ("*|a /b/|*", .italic, "/*|a b|*/"),
        ("[[id:x][ein |Wort|]]", .bold, "[[id:x][ein *|Wort|*]]"), ("|a [[id:x][b]]|", .bold, "*|a [[id:x][b|]]*"), ("|[[id:x]]|", .bold, "*[[|id:x|]]*"),
        ("[[id:x][a |b]] c|", .italic, "[[id:x][a /|b/]] /c|/"),
        // Nothing is formatted inside code, and code takes the place of the others.
        ("~a |b| c~", .bold, "*~a |b| c~*"), ("|a *b* c|", .code, "~|a b c|~"), ("a *|b|* c", .code, "a ~|b|~ c")
    ])
    func formatsCanBeCombined(before: String, format: TextFormat, after: String) {
        #expect(Self.toggle(format, before) == after)
    }

    @Test(arguments: [
        ("|eins\nzwei|", "*|eins*\n*zwei|*"), ("|- eins\n- [ ] zwei|", "- *|eins*\n- [ ] *zwei|*"), ("|* Kopf :tag:|", "* *|Kopf|* :tag:"), ("* TODO |Kopf|", "* TODO *|Kopf|*"),
        ("|eins\n\nzwei|", "*|eins*\n\n*zwei|*"), ("|eins\n#+begin_src c\nint a;\n#+end_src\nzwei|\n", "*|eins*\n#+begin_src c\nint a;\n#+end_src\n*zwei|*\n"),
        ("1. |eins| zwei\r\n", "1. *|eins|* zwei\r\n"), ("  + |x|", "  + *|x|*")
    ])
    func everyLineIsFormattedOnItsOwn(before: String, after: String) {
        #expect(Self.toggle(.bold, before) == after)
        #expect(Self.toggle(.bold, after) == before.replacing("|- eins", with: "- |eins").replacing("|* Kopf :tag:|", with: "* |Kopf| :tag:"))
    }

    @Test(arguments: [
        "|", "a | b", "| |", "|\n|", "#+title: |x|", ": |x|", "# |x|", ":ID: |x|", "#+begin_src\n|x|\n#+end_src", "- |", "*|* a", "|a*b|"
    ])
    func someTextTakesNoFormat(marked: String) {
        #expect(Self.toggle(.bold, marked) == nil)
    }

    @Test func everyFormatComesOffAgainToTheSameText() {
        let source = "Ein Satz, mit (Klammern) und *fett* sowie /kursiv, _beides_ hier/ und [[https://a.de/x_y][einem Link]].\n- [ ] Punkt mit ~code~ darin\n"
        let text = source as NSString
        for format in TextFormat.allCases {
            for location in stride(from: 0, to: text.length, by: 3) {
                for length in [1, 5, 14] where location + length <= text.length {
                    let edit = EmphasisEdit(text: text)
                    let selection = NSRange(location: location, length: length)
                    guard edit.isOn(format, in: selection) == false, let change = edit.toggle(format, in: selection) else {
                        continue
                    }
                    let changed = text.replacingCharacters(in: change.range, with: change.replacement) as NSString
                    #expect(EmphasisEdit(text: changed).isOn(format, in: change.selection) == true)
                    // The letters stay the same whatever the format does.
                    let letters = { (text: NSString) in (text as String).filter { $0.isLetter } }
                    #expect(letters(changed) == letters(text))
                }
            }
        }
    }

    @Test(arguments: [("*|Wort|*", true), ("*Wo|rt*", true), ("|a *b*|", false), ("*a* |b|", false), ("|", false), ("|*a* *b*|", true), ("|*Wort*,|", true)])
    func knowsWhetherAFormatIsOn(marked: String, expected: Bool) {
        let (text, selection) = Self.parse(marked)
        #expect(EmphasisEdit(text: text).isOn(.bold, in: selection) == expected)
    }

    @Test(arguments: [
        ("", ""), (" ", " "), ("ein", "*/ein/*"), ("ein ", "*/ein/* "), ("ein Wort", "*/ein Wort/*"), (" ein ", " */ein/* ")
    ])
    func typedTextGetsItsMarkersAroundTheWords(typed: String, source: String) {
        var typing = FormattedTyping(start: 0, formats: [.bold, .italic])
        typing.typed = typed
        #expect(typing.source == source)
        #expect(FormattedTyping(start: 0, formats: [.code, .bold]).formats == [.bold, .code])
        #expect(["a", " ", "é"].allSatisfy(typing.takes) == true)
        #expect(["", "\n", "*", "@", "a#"].contains(where: typing.takes) == false)
    }
}
