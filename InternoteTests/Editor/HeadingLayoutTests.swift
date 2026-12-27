import AppKit
import Testing

@testable import Internote

/// The gaps around headings once they are laid out.
@MainActor
struct HeadingLayoutTests {
    /// Lays a source out and gives the gap between the text before and after the heading `H`, blank lines included.
    func gaps(_ source: String, _ settings: TypographySettings = .standard) throws -> (above: CGFloat, below: CGFloat) {
        let view = MarkupTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 2_000))
        view.textStorage?.setAttributedString(NoteStyler(settings: settings).styled(source))
        let manager = try #require(view.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        var lines: [(text: String, top: CGFloat, bottom: CGFloat)] = []
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: .ensuresLayout) { fragment in
            if let line = fragment.textLineFragments.first {
                let text = line.attributedString.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let top = fragment.layoutFragmentFrame.minY + line.typographicBounds.minY
                if text.isEmpty == false {
                    lines.append((text, top, top + line.typographicBounds.height))
                }
            }
            return true
        }
        let heading = try #require(lines.firstIndex { $0.text.hasSuffix("* H") })
        let above = heading == 0 ? lines[0].top : lines[heading].top - lines[heading - 1].bottom
        return (above, lines[heading + 1].top - lines[heading].bottom)
    }

    nonisolated static let looks = [
        TypographySettings(), TypographySettings(textSize: .small, paragraphSpacing: .compact), TypographySettings(textSize: .extraLarge, lineSpacing: .loose, paragraphSpacing: .relaxed),
        TypographySettings(readingFont: .sanFrancisco, lineSpacing: .compact)
    ]

    @Test(arguments: Self.looks, ["*", "**", "***", "*****"])
    func aBlankLineAboveIsPartOfTheSpace(settings: TypographySettings, stars: String) throws {
        let without = try self.gaps("Text\n\(stars) H\nText\n", settings)
        let with = try self.gaps("Text\n\n\(stars) H\nText\n", settings)
        // Paragraph spacing and the blank line alone can already be more than a small heading wants.
        #expect(with.above >= without.above - 1)
        #expect(with.above <= without.above * 1.5)
        #expect(abs(with.below - without.below) < 0.5)
    }

    @Test(arguments: Self.looks, ["Text\n* H\nText\n", "Text\n\n* H\n\nText\n", "Text\n*** H\n\nText\n", "Text\n\n**** H\nText\n", "* A\n** H\n\nText\n"])
    func aHeadingIsCloserToTheTextAfterIt(settings: TypographySettings, source: String) throws {
        let gaps = try self.gaps(source, settings)
        #expect(gaps.above > gaps.below * 1.15)
    }

    @Test func aFirstHeadingHasNoSpaceAboveAndASubheadingStaysClose() throws {
        #expect(try self.gaps("* H\nText\n").above == 0)
        let line = 15 * 1.2 * 1.3
        #expect(abs(try self.gaps("Text\n** H\nText\n").above - 1.5 * line) < 1)
        #expect(abs(try self.gaps("* A\n** H\nText\n").above - 0.75 * line) < 1)
    }

    @Test(arguments: ["\n\n* H", "* H", "* H\n* H\n\n\n", "Text\n* H\n:PROPERTIES:\n:ID: x\n:END:\n"])
    func everySourceStaysAsItIs(source: String) {
        #expect(NoteStyler(settings: .standard).styled(source).string == source)
    }
}
