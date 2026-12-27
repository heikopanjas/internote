import Foundation
import Testing

@testable import Internote

struct FoldsTests {
    static let source = "intro\n* A\na\n** A1\na1\n*** A11\nx\n** A2\n\n* B\n* C\nc\n"
    static var text: NSString {
        return Self.source as NSString
    }

    /// The lines that show, with `…` after a folded heading.
    static func shown(_ folds: Folds, in text: NSString) -> String {
        var lines: [String] = []
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byParagraphs) { line, range, _, _ in
            if folds.hidesLine(at: range.location) == false {
                lines.append((line ?? "") + (folds.fold(withHeadingAt: range.location) == nil ? "" : "…"))
            }
        }
        return lines.joined(separator: "|")
    }

    static func level(_ folds: Folds, _ line: String, in text: NSString = Self.text) throws -> Folds {
        let outline = Outline(text)
        return folds.togglingLevel(of: try #require(outline.heading(at: text.range(of: "\(line)\n").location)), in: outline)
    }

    static func section(_ folds: Folds, _ line: String, in text: NSString = Self.text) throws -> Folds {
        let outline = Outline(text)
        return folds.togglingSection(of: try #require(outline.heading(at: text.range(of: "\(line)\n").location)), in: outline)
    }

    @Test func aHeadingOpensByItsNextLevel() throws {
        var folds = try Self.level(Folds(), "* A")
        #expect(Self.shown(folds, in: Self.text) == "intro|* A…|* B|* C|c")
        folds = try Self.level(folds, "* A")
        #expect(Self.shown(folds, in: Self.text) == "intro|* A|a|** A1…|** A2||* B|* C|c")
        folds = try Self.level(folds, "** A1")
        #expect(Self.shown(folds, in: Self.text) == "intro|* A|a|** A1|a1|*** A11…|** A2||* B|* C|c")
        folds = try Self.level(folds, "* A")
        #expect(Self.shown(folds, in: Self.text) == "intro|* A…|* B|* C|c")
        // Nothing to hide.
        #expect(try Self.level(folds, "* B") == folds)
    }

    @Test func aSectionOpensAndFoldsAsAWhole() throws {
        let all = try Self.section(Folds(), "* A")
        #expect(Self.shown(all, in: Self.text) == "intro|* A…|* B|* C|c")
        #expect(Self.shown(try Self.level(all, "* A"), in: Self.text) == "intro|* A|a|** A1…|** A2||* B|* C|c")
        #expect(try Self.section(all, "* A").isEmpty == true)
        // Anything folded in it opens.
        #expect(try Self.section(Self.level(Folds(), "*** A11"), "* A").isEmpty == true)
    }

    @Test func aFoldKnowsWhatItHides() throws {
        let folds = try Self.section(Self.section(Folds(), "* A"), "* C")
        let length = Self.text.length
        let heading = Self.text.range(of: "* A")
        #expect(folds.fold(hiding: heading.location, in: length) == nil)
        #expect(folds.fold(hiding: heading.upperBound, in: length) == nil)
        #expect(folds.fold(hiding: heading.upperBound + 1, in: length)?.heading == heading)
        #expect(folds.fold(hiding: Self.text.range(of: "* B").location, in: length) == nil)
        #expect(folds.fold(hiding: length, in: length)?.heading == Self.text.range(of: "* C"))
        #expect(folds.revealing(Self.text.range(of: "x\n").location) == (try Self.section(Folds(), "* C")))
        #expect(Folds().hidesLine(at: 0) == false)
    }

    /// Replaces a part of the text and returns what still shows.
    static func edit(_ folds: Folds, _ target: String, _ replacement: String, in text: NSString = Self.text) -> String {
        let range = text.range(of: target)
        let result = text.replacingCharacters(in: range, with: replacement) as NSString
        let edited = NSRange(location: range.location, length: (replacement as NSString).length)
        return Self.shown(folds.following(edited, changeInLength: edited.length - range.length, in: result), in: result)
    }

    @Test func aFoldFollowsItsHeading() throws {
        let folds = try Self.level(Folds(), "* A")
        #expect(Self.edit(folds, "ntro", "ntro!") == "intro!|* A…|* B|* C|c")
        #expect(Self.edit(folds, "intro\n", "") == "* A…|* B|* C|c")
        #expect(Self.edit(folds, "intro\n", "intro\n\n") == "intro||* A…|* B|* C|c")
        // Its title and its level can change, and it can move.
        #expect(Self.edit(folds, "* A\n", "* A new\n") == "intro|* A new…|* B|* C|c")
        #expect(Self.edit(folds, "* A\na\n** A1\na1\n*** A11\nx\n** A2", "** A\na\n*** A1\na1\n**** A11\nx\n*** A2") == "intro|** A…|* B|* C|c")
        #expect(Self.edit(folds, "* A\na\n** A1\na1\n*** A11\nx\n** A2\n\n* B", "* B\n\n* A\na\n** A1\na1\n*** A11\nx\n** A2") == "intro|* B||* A…|* C|c")
        #expect(Self.edit(folds, "c\n", "c\n* D\nd") == "intro|* A…|* B|* C|c|* D|d")
        #expect(Self.edit(Folds(), "intro", "text") == "text|* A|a|** A1|a1|*** A11|x|** A2||* B|* C|c")
    }

    /// What typing does with every key: one letter more, in a line that is no heading.
    @Test func typingInTextMovesTheFoldsAfterIt() throws {
        let folds = try Self.level(Self.level(Folds(), "* A"), "* C")
        let text = Self.text.replacingCharacters(in: NSRange(location: 3, length: 0), with: "x") as NSString
        let typed = folds.following(NSRange(location: 3, length: 1), changeInLength: 1, in: text)
        #expect(Self.shown(typed, in: text) == "intxro|* A…|* B|* C…")
        #expect(typed.shown.map(\.hidden.location) == folds.shown.map { $0.hidden.location + 1 })
        // The same as reading the text again.
        #expect(typed == typed.restored(in: Outline(text)))
        #expect(folds.following(NSRange(location: 3, length: 0), changeInLength: 0, in: Self.text) == folds)
    }

    @Test func aChangeOfWhatItHidesOpensIt() throws {
        let folds = try Self.level(Folds(), "* A")
        let open = "intro|* A|a|** A1|a1|*** A11|x|** A2||"
        #expect(Self.edit(folds, "a1\n", "a2\n").contains("** A1|a2") == true)
        #expect(Self.edit(folds, "a1", "a1x").contains("** A1|a1x") == true)
        // The next heading becomes text below it, or a heading below it.
        #expect(Self.edit(folds, "* B", "B") == open + "B|* C|c")
        #expect(Self.edit(folds, "* B", "** B") == open + "** B|* C|c")
        #expect(Self.edit(folds, "* A\n", "A\n") == "intro|A|a|** A1|a1|*** A11|x|** A2||* B|* C|c")
        #expect(Self.edit(folds, "* A\n", "* \nA\n").hasPrefix("intro|* |A|a|") == true)
    }

    @Test func equalHeadingsKeepTheirOwnFolds() throws {
        let text: NSString = "* A\nx\n* A\nx\n* A\ny\n"
        let outline = Outline(text)
        let folds = Folds().togglingLevel(of: try #require(outline.heading(at: 6)), in: outline).togglingLevel(of: try #require(outline.heading(at: 0)), in: outline)
        #expect(Self.edit(folds, "y", "z", in: text) == "* A…|* A…|* A|z")
        #expect(Self.shown(folds.restored(in: outline), in: text) == "* A…|* A…|* A|y")
        #expect(folds.restored(in: Outline("")).isEmpty == true)
    }
}
