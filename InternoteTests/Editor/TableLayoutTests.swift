import AppKit
import IntertextPresentation
import IntertextStyle
import Testing

@testable import Internote

@MainActor
struct TableLayoutTests {
    let styler = NoteStyler(settings: .standard)

    func table(_ source: String) throws -> DrawnTable {
        return try #require(self.styler.styled(source).attribute(NoteStyler.tableAttribute, at: 0, effectiveRange: nil) as? DrawnTable)
    }

    func texts(_ table: DrawnTable) -> [[String]?] {
        return table.rows.map { row in
            switch row {
                case .cells(let cells):
                    return cells.map(\.string)
                case .rule:
                    return ["-"]
                case .hidden:
                    return nil
            }
        }
    }

    func weight(of cell: NSAttributedString) -> CGFloat {
        let traits = (cell.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any]
        return traits?[.weight] as? CGFloat ?? 0
    }

    // MARK: - Cells

    @Test func cellsShowWhatTheyMean() throws {
        let table = try self.table("| *a* /b/ | [[https://a.de]] x [[b][c]] |\n|---|\n| ü 🥛 \\vert{} y \\vertex | |\n| z")
        #expect(self.texts(table) == [["a b", "https://a.de x c"], ["-"], ["ü 🥛 | y \\vertex", ""], ["z"]])
        guard case .cells(let first) = table.rows[0] else {
            Issue.record("expected cells")
            return
        }
        #expect(first[1].attribute(.link, at: 0, effectiveRange: nil) as? String == "https://a.de")
        #expect(first[1].attribute(.link, at: 13, effectiveRange: nil) == nil)
        #expect(first[1].attribute(.link, at: 15, effectiveRange: nil) as? String == "b")
        #expect(table.edges == 0 ... 3)
    }

    @Test func codeAndSpacesAtTheEndAreFine() throws {
        #expect(self.texts(try self.table("| ~c~ | a  \n")) == [["c", "a"]])
    }

    @Test func aTableInAnItemStartsBelowItsText() throws {
        let styled = self.styler.styled("- Eintrag\n  | a |\n  - tiefer\n    | b |\n")
        let tables = [12, 30].map { styled.attribute(NoteStyler.tableAttribute, at: $0, effectiveRange: nil) as? DrawnTable }
        let indents = tables.compactMap { $0?.indent }
        #expect(indents.count == 2)
        #expect(indents[0] > 5)
        #expect(indents[1] > indents[0] + 15)
        let shown = try #require(DrawnTable.shown(in: styled, range: NSRange(location: 10, length: 8), width: 300))
        #expect((shown.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.firstLineHeadIndent == indents[0])
    }

    /// Never happens with a table's own lines, but would mix up its cells.
    @Test func linesThatArentTheRowsStayText() {
        let text = NSMutableAttributedString(string: "| a |\n| b |\n")
        let whole = NSRange(location: 0, length: text.length)
        let block = PresentationBlock(kind: .table(rows: [.rule]), textStyle: .builtInDefault)
        self.styler.draw(block, rows: [.rule], lines: whole, indent: nil, in: text, map: SourceMap(text: text.mutableString, range: whole, sourceStart: 0))
        #expect(text.attribute(NoteStyler.tableAttribute, at: 0, effectiveRange: nil) == nil)
    }

    @Test(arguments: [
        ("| a |\n|---|\n| 1 |", [true, false]), ("|---|\n| a |\n|---|\n| 1 |\n|---|\n| 2 |\n|---|", [true, false, false]),
        ("| a |\n| 1 |", [false, false]), ("| a |\n|---|", [false]), ("| <l> |\n| a |\n|---|\n| 1 |", [true, false])
    ])
    func theHeaderIsAboveTheFirstRule(source: String, isBold: [Bool]) throws {
        let weights = try self.table(source).rows.compactMap { row -> CGFloat? in
            if case .cells(let cells) = row {
                return self.weight(of: cells[0])
            }
            return nil
        }
        #expect(weights.map { $0 > 0.2 } == isBold)
    }

    @Test func linesAtTheEdgesAreThereAnyway() throws {
        let table = try self.table("|---|\n| a |\n|---|\n| b |\n|---|\n")
        #expect(self.texts(table) == [nil, ["a"], ["-"], ["b"], nil])
        #expect(table.edges == 1 ... 3)
        let layout = table.layout(width: 300)
        #expect(layout.height(ofRow: 0) == 0)
        #expect(layout.height(ofRow: 2) == 1)
        #expect(layout.cells(ofRow: 2).isEmpty == true)
        #expect(table.layout(width: 300) === layout)
        // It takes no place, but whoever draws it gets an empty picture.
        #expect(TableRowAttachment(table: table, row: 0, layout: layout).image?.tiffRepresentation != nil)
        #expect(table.layout(width: 301) !== layout)
    }

    @Test(arguments: [
        ("| Preis |\n|---|\n| 1,50 € |\n| 12 |", NSTextAlignment.right), ("| a |\n| b |\n| 1 |", .left), ("| <c> |\n| 1 |", .center), ("| <r10> |\n| a |", .right),
        ("| <l> |\n| 1 |", .left), ("| <10> |\n| 1 |", .right), ("| 3 % |\n| −4.5 |", .right), ("| |\n| |", .left), ("| <x> |\n| <> |", .left)
    ])
    func alignmentFollowsCookiesOrNumbers(source: String, alignment: NSTextAlignment) throws {
        #expect(try self.table(source).alignments == [alignment])
    }

    @Test func onlyRowsWithCellsAreDrawn() {
        for source in ["|---+---|\n", "| <r> |\n", "|\n"] {
            #expect(self.styler.styled(source).attribute(NoteStyler.tableAttribute, at: 0, effectiveRange: nil) == nil)
        }
        #expect(TableRowAttachment(coder: NSCoder()) == nil)
    }

    // MARK: - Widths

    @Test func columnsAreAsWideAsTheirText() throws {
        let layout = try self.table("| kurz | etwas länger | |\n| a |").layout(width: 600)
        #expect(layout.scale == 1)
        #expect(layout.columns.count == 3)
        #expect(layout.columns[0] < layout.columns[1])
        #expect(layout.columns[2] == 15)
        #expect(layout.width < 200)
        let frames = layout.cells(ofRow: 0).map(\.frame)
        #expect(frames[1].minX == layout.columns[0] + layout.gap)
        #expect(layout.cells(ofRow: 1).count == 1)
    }

    @Test func longCellsWrapAndShortOnesStay() throws {
        let long = String(repeating: "viele Worte ", count: 20)
        let table = try self.table("| Name | \(long) | \(long) |\n| x | y | z |")
        let layout = table.layout(width: 400)
        #expect(layout.scale == 1)
        #expect(abs(layout.width - 400) < 0.01)
        #expect(layout.columns[0] == table.layout(width: 5_000).columns[0])
        #expect(abs(layout.columns[1] - layout.columns[2]) < 0.01)
        #expect(layout.height(ofRow: 0) > 5 * layout.height(ofRow: 1))
    }

    @Test func aTableThatIsTooWideGetsSmallerAndThenBreaksWords() throws {
        let table = try self.table("| Donaudampfschifffahrt | Donaudampfschifffahrt | x |")
        let whole = table.layout(width: 1_000)
        let smaller = table.layout(width: whole.width * 0.9)
        #expect(smaller.scale > TableLayout.leastScale)
        #expect(smaller.scale < 1)
        #expect(smaller.height(ofRow: 0) < whole.height(ofRow: 0))
        #expect(smaller.width <= whole.width * 0.9 + 0.01)
        let font = smaller.cells(ofRow: 0)[0].text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(abs((font?.pointSize ?? 0) - 15 * smaller.scale) < 0.01)
        let broken = table.layout(width: whole.width * 0.5)
        #expect(broken.scale == TableLayout.leastScale)
        #expect(broken.height(ofRow: 0) > smaller.height(ofRow: 0))
        #expect(broken.width <= whole.width * 0.5 + 0.01)
        // The short column doesn't pay for the long ones.
        #expect(abs(broken.columns[2] - 12) < 0.01)
    }

    @Test func widthsAreShared() {
        #expect(TableLayout.shared(100, least: [10, 10], most: [20, 300]).map { $0.rounded() } == [20, 80])
        #expect(TableLayout.shared(100, least: [10, 60], most: [300, 300]).map { $0.rounded() } == [40, 60])
        #expect(TableLayout.shared(100, least: [40, 60], most: [300, 300]) == [40, 60])
        #expect(TableLayout.shared(100, least: [10, 200, 200], most: [10, 300, 300]).map { $0.rounded() } == [10, 45, 45])
    }

    // MARK: - Links

    @Test func aLinkIsFoundWhereItsTextIs() throws {
        let table = try self.table("| [[a][Link]] | text |")
        let layout = table.layout(width: 400)
        #expect(layout.link(ofRow: 0, at: CGPoint(x: 5, y: 12)) as? String == "a")
        #expect(layout.link(ofRow: 0, at: CGPoint(x: layout.columns[0] + layout.gap + 5, y: 12)) == nil)
        #expect(layout.link(ofRow: 0, at: CGPoint(x: layout.columns[0] + 5, y: 12)) == nil)
        #expect(layout.link(ofRow: 0, at: CGPoint(x: 5, y: 200)) == nil)
        // Beside the text of a cell that is wider, and in one without any.
        let other = try self.table("| [[a][L]] | |\n| breiter |").layout(width: 400)
        #expect(other.link(ofRow: 0, at: CGPoint(x: 40, y: 12)) == nil)
        #expect(other.link(ofRow: 0, at: CGPoint(x: other.columns[0] + other.gap + 2, y: 12)) == nil)
    }

    // MARK: - Styling a part of the text

    /// A change in one line styles the whole table, or its rows would belong to different ones.
    @Test func stylingOneLineStylesTheWholeTable() throws {
        let source = "x\n| a |\n| b |\n| c |\ny\n"
        let whole = self.styler.styled(source)
        for location in [0, 3, 9, 15, 21] {
            let text = NSMutableAttributedString(attributedString: whole)
            let string = text.mutableString
            let lines = NoteStyler.wholeTables(around: string.paragraphRange(for: NSRange(location: location, length: 0)), in: string)
            #expect(lines == ([0: NSRange(location: 0, length: 2), 21: NSRange(location: 20, length: 2)][location] ?? NSRange(location: 2, length: 18)))
        }
    }
}
