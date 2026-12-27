import AppKit
import Testing

@testable import Internote

/// Where the lines of list items start once they are laid out.
@MainActor
struct ListLayoutTests {
    static let long = "ein langer Punkt, der über mehr als eine Zeile geht, damit man den Umbruch sieht und die Zeilen vergleichen kann"

    /// Lays a source out in a narrow view and gives the start of every line on screen, by the words it begins with.
    func lineStarts(_ source: String, _ settings: TypographySettings = .standard, width: CGFloat = 420) throws -> [(text: String, x: CGFloat)] {
        let view = MarkupTextView(frame: NSRect(x: 0, y: 0, width: width, height: 2_000))
        view.textContainer?.lineFragmentPadding = 0
        view.textStorage?.setAttributedString(NoteStyler(settings: settings, language: "de").styled(source))
        let manager = try #require(view.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        var starts: [(String, CGFloat)] = []
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: .ensuresLayout) { fragment in
            for line in fragment.textLineFragments {
                let string = line.attributedString.string as NSString
                // The first letter, past the marker and the spaces.
                let letter = string.rangeOfCharacter(from: .letters.subtracting(CharacterSet(charactersIn: "X")), options: [], range: line.characterRange)
                if letter.location != NSNotFound {
                    let text = string.substring(with: NSRange(location: letter.location, length: line.characterRange.upperBound - letter.location))
                    starts.append((text, fragment.layoutFragmentFrame.minX + line.typographicBounds.minX + line.locationForCharacter(at: letter.location).x))
                }
            }
            return true
        }
        return starts
    }

    @Test(arguments: [
        TypographySettings(), TypographySettings(textSize: .extraLarge, alignment: .justified, bullets: .byLevel, checkboxes: .seal, checkboxSize: .large),
        TypographySettings(readingFont: .sanFrancisco, characterSpacing: .wide, bullets: .asTyped, checkboxes: .asTyped)
    ])
    func wrappedLinesStartBelowTheText(settings: TypographySettings) throws {
        for marker in ["- ", "+ ", "9. ", "10. ", "- [ ] ", "- [X] ", "1. [-] ", "-   "] {
            for width in stride(from: 380.0, to: 460, by: 16) {
                let starts = try self.lineStarts("\(marker)\(Self.long)\n", settings, width: width)
                #expect(starts.count > 1)
                #expect(starts.allSatisfy { abs($0.x - starts[0].x) < 0.5 } == true, "\(marker) at \(width)")
            }
        }
    }

    @Test func eachLevelMovesInByTheSameStep() throws {
        let starts = try self.lineStarts("- Eins\n  - Zwei\n    - Drei\n- Vier\n").map(\.x)
        #expect(abs(starts[1] - starts[0] - 24) < 0.5)
        #expect(abs(starts[2] - starts[1] - 24) < 0.5)
        #expect(starts[3] == starts[0])
        // A list the source indents deeper keeps the room its spaces need.
        let deep = try self.lineStarts("- Eins\n\(String(repeating: " ", count: 12))- Zwei\n").map(\.x)
        #expect(deep[1] - deep[0] > 40)
    }

    @Test func laterLinesAndParagraphsOfAnItemStartBelowItsText() throws {
        let source = "- [X] Erstens\n  im Text umbrochen\n\n  Zweiter Absatz\n  - Unterpunkt\n\n    Noch ein Absatz\n\nDanach\n"
        let starts = try self.lineStarts(source)
        #expect(starts.map(\.text.first) == ["E", "i", "Z", "U", "N", "D"])
        #expect(abs(starts[1].x - starts[0].x) < 0.5)
        #expect(abs(starts[2].x - starts[0].x) < 0.5)
        #expect(abs(starts[4].x - starts[3].x) < 0.5)
        #expect(starts[5].x == 0)
    }

    @Test(arguments: ["- a\n-\n", "- ", "- a\n- ", "\t- a\n", "  - a\n\n\tb\n", "- a\n\t- b\n\t  c\n", "1. a\n   b"])
    func everySourceStaysAsItIs(source: String) {
        #expect(NoteStyler(settings: .standard).styled(source).string == source)
    }

    @Test func spacesAreDrawnAsEmptyPlaces() throws {
        let text = NoteStyler(settings: .standard).styled("- Eins\n  - Zwei\n")
        let shown = try #require(ListMarker.shown(in: text, range: NSRange(location: 7, length: 9)))
        #expect(shown.string == "\u{FFFC}\u{FFFC}•\u{FFFC}Zwei\n")
        let widths = [0, 1].compactMap { (shown.attribute(.attachment, at: $0, effectiveRange: nil) as? NSTextAttachment)?.bounds.width }
        #expect(widths == [12, 12])
    }
}
