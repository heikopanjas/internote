import Foundation
import IntertextCore
import IntertextNormalize
import IntertextOrg
import IntertextText
import Testing

@testable import Internote

/// The parts of a note's source that the app hides or changes are those Intertext reads too, whatever the note looks like.
struct FileDrawerTests {
    /// SplitMix64, so a failing seed can be run again.
    struct Generator: RandomNumberGenerator {
        var seed: UInt64

        mutating func next() -> UInt64 {
            self.seed &+= 0x9E37_79B9_7F4A_7C15
            var value = self.seed
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    static let lines = [
        ":PROPERTIES:", "  :properties: ", ":ID: abc", " :X: y", ":X:", ":X:y", ":X:\ty", "\t:X: y", ": x", ":END:", " :end: ", "", "  ", "\t", "Text", "#+TITLE: T", "#+FILETAGS: :a:",
        "* H", ":a b: c", "::"
    ]

    /// Where Intertext ends the drawer of the file; 0 without one.
    static func parsedEnd(_ source: String) -> Int {
        for node in OrgParser().syntaxTree(source).nodes {
            if case .propertyDrawer(let drawer) = node {
                return drawer.fullSpan.end.utf8Offset
            }
        }
        return 0
    }

    @Test(arguments: UInt64(0) ..< 40)
    func drawersAreThoseTheParserFinds(seed: UInt64) {
        var random = Generator(seed: seed)
        for _ in 0 ..< 200 {
            var source = [":PROPERTIES:", " :PROPERTIES:", ""].randomElement(using: &random) ?? ""
            for _ in 0 ..< Int.random(in: 0 ... 5, using: &random) {
                source += ["\n", "\r\n", "\r"].randomElement(using: &random) ?? ""
                source += Self.lines.randomElement(using: &random) ?? ""
            }
            #expect(NoteKeywordLines(source).drawerEnd == Self.parsedEnd(source), "\(source.debugDescription)")
        }
    }

    static let shifted = ["\n:PROPERTIES:\n:ID: abc\n:END:\nText\n", "  :PROPERTIES:\n  :ID: abc\n  :END:\nText\n", "\r\n \r\n:PROPERTIES:\r\n:ID: abc\r\n:END:\r\nText\r\n"]

    /// Whatever is added goes below the drawer, or the note would lose its ID, and taking it out leaves every byte.
    @Test(arguments: Self.shifted)
    func theDrawerStaysFirst(source: String) throws {
        let home = Mention(kind: .context, name: "Home")
        let changes: [(add: [TextReplacement], remove: (String) -> [TextReplacement])] = [
            (NoteTitle.setting("Neu", in: source), { _ in [] }), (NoteFileTags.adding(home, to: source), { NoteFileTags.removing(home, from: $0) }),
            (NoteSharing.setting(.private, in: source), { NoteSharing.setting(nil, in: $0) })
        ]
        for change in changes {
            let changed = try TextSnapshot(source).replacing(change.add).string
            #expect(changed != source)
            let document = Normalizer().normalize(org: OrgParser().syntaxTree(changed)).document
            #expect(document.id == "abc")
            let edits = change.remove(changed)
            // A title keeps its line.
            if edits.isEmpty == false {
                let restored = try TextSnapshot(changed).replacing(edits).string
                #expect(restored.isIdentical(to: source) == true)
            }
        }
    }

    /// A drawer someone hasn't finished is text, and so is what follows it, up to the next drawer that is whole.
    @Test(arguments: [
        ":PROPERTIES:\n:ID: x\nText\n* H\n:PROPERTIES:\n:X: y\n:END:\nMehr\n", ":PROPERTIES:\n:ID: x\n", ":PROPERTIES:\nkein Wert\n:END:\nText\n", "\n:PROPERTIES:\n:END:\nText\n"
    ])
    func anythingElseShows(source: String) {
        #expect(NoteHeader.end(of: source) == 0)
    }
}
