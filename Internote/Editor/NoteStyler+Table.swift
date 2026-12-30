import AppKit
import IntertextPresentation
import IntertextStyle

extension NoteStyler {
    /// Marks the lines of a table that is drawn; its value is the `DrawnTable`.
    internal static let tableAttribute = NSAttributedString.Key("internote.table")
    /// Which of the table's lines a line is.
    internal static let tableRowAttribute = NSAttributedString.Key("internote.tableRow")

    /// The lines around a region that belong to a table touching it: a table is drawn from all of its lines.
    internal static func wholeTables(around region: NSRange, in string: NSString) -> NSRange {
        var region = region
        while region.location > 0, region.length > 0, Self.isTableLine(at: region.location, in: string) == true {
            let line = string.paragraphRange(for: NSRange(location: region.location - 1, length: 0))
            guard Self.isTableLine(at: line.location, in: string) == true else {
                break
            }
            region = NSUnionRange(region, line)
        }
        while region.upperBound < string.length, region.length > 0, Self.isTableLine(at: region.upperBound, in: string) == true {
            let last = string.paragraphRange(for: NSRange(location: region.upperBound - 1, length: 0))
            guard Self.isTableLine(at: last.location, in: string) == true else {
                break
            }
            region = NSUnionRange(region, string.paragraphRange(for: NSRange(location: region.upperBound, length: 0)))
        }
        return region
    }

    private static func isTableLine(at location: Int, in string: NSString) -> Bool {
        var location = location
        while location < string.length, [0x20, 0x09].contains(string.character(at: location)) == true {
            location += 1
        }
        return location < string.length && string.character(at: location) == 0x7C
    }

    /// Marks a table's lines with how it is drawn. The lines keep their text and its look, which show while the table is typed.
    internal func draw(_ block: PresentationBlock, rows: [PresentationTableRow], lines: NSRange, indent: CGFloat?, in text: NSMutableAttributedString, map: SourceMap) {
        let string = text.mutableString
        var places: [NSRange] = []
        while (places.last?.upperBound ?? lines.location) < lines.upperBound {
            places.append(string.paragraphRange(for: NSRange(location: places.last?.upperBound ?? lines.location, length: 0)))
        }
        guard places.count == rows.count else {
            return
        }
        let cells = zip(rows, places).map { row, line -> [NSRange]? in
            return row == .rule ? nil : Self.cells(of: line, in: string)
        }
        let sources = cells.map { $0?.map { string.substring(with: $0) } }
        let cookies = sources.map { $0.map(Self.cookies(of:)) ?? [] }
        let alignments = Self.alignments(of: sources, cookies: cookies)
        let header = Self.headerRows(sources, cookies: cookies)
        let font = self.typography.font(block.textStyle)
        let look = CellLook(block: block, lineHeight: ((font.ascender - font.descender + font.leading) * 1.12).rounded(.up))
        var runs = ArraySlice(block.runs)
        var drawn: [DrawnTable.Row] = []
        for (index, row) in rows.enumerated() {
            guard case .cells(let counts) = row, let ranges = cells[index] else {
                drawn.append(.rule)
                continue
            }
            let texts = zip(zip(counts, ranges), alignments).map { cell, alignment in
                let text = self.text(of: cell.1, runs: runs.prefix(cell.0), look: look, isHeader: index < header, alignment: alignment, string: string, map: map)
                runs = runs.dropFirst(cell.0)
                return text
            }
            drawn.append(cookies[index].isEmpty == true ? .cells(texts) : .hidden)
        }
        guard let table = DrawnTable(rows: drawn, alignments: alignments, textSize: CGFloat(block.textStyle.fontSize), indent: indent ?? 0) else {
            return
        }
        text.addAttribute(Self.tableAttribute, value: table, range: lines)
        for (index, line) in places.enumerated() {
            text.addAttribute(Self.tableRowAttribute, value: index, range: line)
        }
    }

    /// What all cells of a table have in common.
    private struct CellLook {
        let block: PresentationBlock
        let lineHeight: CGFloat
    }

    // MARK: - Cells

    /// The cells of a table's line, without the spaces around their text, as Intertext reads them.
    private static func cells(of line: NSRange, in string: NSString) -> [NSRange] {
        let end = line.upperBound - string.substring(with: line).utf16.reversed().prefix { $0 == 0x0A || $0 == 0x0D }.count
        let isSpace = { (location: Int) in [0x20, 0x09].contains(string.character(at: location)) }
        var cells: [NSRange] = []
        // Past the first bar, and always past the spaces before a text.
        var location = string.range(of: "|", options: [], range: line).upperBound
        let skipSpaces = {
            while location < end, isSpace(location) == true {
                location += 1
            }
        }
        skipSpaces()
        while location < end {
            let bar = string.range(of: "|", options: [], range: NSRange(location: location, length: end - location)).location
            let next = bar == NSNotFound ? end : bar
            var last = next
            while last > location, isSpace(last - 1) == true {
                last -= 1
            }
            cells.append(NSRange(location: location, length: last - location))
            location = next + 1
            skipSpaces()
        }
        return cells
    }

    /// What a cell shows: its runs, and the targets of links without a description, which have no run.
    private func text(
        of cell: NSRange, runs: ArraySlice<PresentationRun>, look: CellLook, isHeader: Bool, alignment: NSTextAlignment, string: NSString, map: SourceMap
    ) -> NSAttributedString {
        var pieces: [(location: Int, text: NSAttributedString)] = []
        for run in runs {
            let run = PresentationRun(text: run.text, textStyle: self.style(run.textStyle, isHeader: isHeader), decorations: run.decorations, origins: run.origins)
            var attributes = self.typography.attributes(for: run, in: look.block, language: self.language)
            attributes[.link] = run.decorations.compactMap(Self.destination(of:)).first
            for origin in run.origins.prefix(1) {
                pieces.append((map.location(forSource: origin.source.lowerBound), NSAttributedString(string: run.text, attributes: attributes)))
            }
        }
        let source = string.substring(with: cell)
        for match in OrgLinks.matches(in: source) where match.label == nil {
            var attributes = self.typography.attributes(text: self.style(look.block.textStyle, isHeader: isHeader), block: look.block.blockStyle, language: self.language)
            attributes[.link] = String(match.target)
            attributes[.foregroundColor] = NSColor.controlAccentColor
            pieces.append((cell.location + NSRange(match.range, in: source).location, NSAttributedString(string: String(match.target), attributes: attributes)))
        }
        let text = NSMutableAttributedString()
        for piece in pieces.sorted(by: { $0.location < $1.location }) {
            text.append(piece.text)
        }
        // How org writes a bar that doesn't end a cell.
        for match in text.string.matches(of: /\\vert(?:\{\}|(?![A-Za-z]))/).reversed() {
            text.replaceCharacters(in: NSRange(match.range, in: text.string), with: "|")
        }
        self.finish(text, alignment: alignment, lineHeight: look.lineHeight)
        return text
    }

    /// A header is as heavy as bold text.
    private func style(_ style: TextStyle, isHeader: Bool) -> TextStyle {
        return isHeader == true ? self.theme.rules.filter { $0.selector == .strong }.reduce(style) { $1.textStyle.applied(to: $0) } : style
    }

    private static func destination(of decoration: RunDecoration) -> String? {
        if case .link(let destination, _) = decoration {
            return destination
        }
        return nil
    }

    /// Gives a cell's text its lines, and right-aligned numbers figures of one width.
    private func finish(_ cell: NSMutableAttributedString, alignment: NSTextAlignment, lineHeight: CGFloat) -> Void {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.minimumLineHeight = lineHeight
        style.maximumLineHeight = lineHeight
        let whole = NSRange(location: 0, length: cell.length)
        cell.addAttribute(.paragraphStyle, value: style, range: whole)
        guard alignment == .right else {
            return
        }
        cell.enumerateAttribute(.font, in: whole) { value, range, _ in
            if let font = (value as? NSFont).flatMap(NotesFontProvider.withTabularFigures(_:)) {
                cell.addAttribute(.font, value: font, range: range)
            }
        }
    }

    // MARK: - Columns

    /// The alignment of every column: what the last cookie says, else right for numbers. Rows of cookies don't count as rows.
    private static func alignments(of rows: [[String]?], cookies: [[NSTextAlignment?]]) -> [NSTextAlignment] {
        let texts = zip(rows, cookies).compactMap { row, cookies in cookies.isEmpty == true ? row : nil }
        return (0 ..< (texts.map(\.count).max() ?? 0)).map { column in
            let chosen = cookies.compactMap { column < $0.count ? $0[column] : nil }.last
            let isNumeric = Self.isNumeric(texts.compactMap { column < $0.count ? $0[column] : nil })
            return chosen ?? (isNumeric == true ? .right : .left)
        }
    }

    /// The alignments a row of cookies such as `<r>` or `<c10>` sets; empty when it is an ordinary row. A width in a cookie is for Emacs.
    private static func cookies(of row: [String]) -> [NSTextAlignment?] {
        let alignments: [Substring: NSTextAlignment] = ["l": .left, "c": .center, "r": .right]
        var cookies: [NSTextAlignment?] = []
        var isCookieRow = false
        for cell in row {
            guard cell.isEmpty == false else {
                cookies.append(nil)
                continue
            }
            guard let match = cell.wholeMatch(of: /<([lcr]?)(\d*)>/), cell != "<>" else {
                return []
            }
            isCookieRow = true
            cookies.append(alignments[match.1])
        }
        return isCookieRow == true ? cookies : []
    }

    /// Whether at least half of a column's texts are numbers, as org decides it. A currency or a percent sign beside a number is fine.
    private static func isNumeric(_ texts: [String]) -> Bool {
        let filled = texts.filter { $0.isEmpty == false }
        let numbers = filled.filter { $0.wholeMatch(of: /[<>~]?[€$£]?\s?[-+−^.,0-9]*[0-9][-+−^.,0-9eEdDx()%:]*\s?[%€$£]?/) != nil }
        return filled.isEmpty == false && 2 * numbers.count >= filled.count
    }

    /// How many lines are the header: those before the first rule that has rows on both sides.
    private static func headerRows(_ rows: [[String]?], cookies: [[NSTextAlignment?]]) -> Int {
        let isText = zip(rows, cookies).map { row, cookies in row != nil && cookies.isEmpty == true }
        guard let first = isText.firstIndex(of: true), let rule = rows.indices.dropFirst(first).first(where: { rows[$0] == nil }) else {
            return 0
        }
        return isText.dropFirst(rule).contains(true) == true ? rule : 0
    }
}
