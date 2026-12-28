/// Puts the texts of a web page together, with the breaks and spaces between them as a browser would show them.
internal struct HTMLTextWriter {
    internal private(set) var text = ""
    /// The line breaks due before the next text; they add nothing at the start and the end.
    private var breaks = 0
    private var needsSpace = false
    /// What the next text's line starts with.
    private var marker = ""
    private var listLevel = 0
    private var preformattedLevel = 0
    /// The link the next texts belong to, what they say, and whether a space is due between two of them.
    private var link: (address: WebAddress, label: String, needsSpace: Bool)?

    internal mutating func startLine() -> Void {
        self.end(line: 1)
    }

    internal mutating func startParagraph() -> Void {
        self.end(line: self.listLevel > 0 ? 1 : 2)
    }

    private mutating func end(line breaks: Int) -> Void {
        self.breaks = max(self.breaks, breaks)
        // Blocks inside a link are parts of one label.
        self.link?.needsSpace = true
    }

    internal mutating func startHeading(level: Int) -> Void {
        self.end(line: 2)
        self.marker = String(repeating: "*", count: level) + " "
    }

    /// Ends a heading or an item. An empty one leaves no marker behind.
    internal mutating func endMarked() -> Void {
        self.marker = ""
        self.startParagraph()
    }

    internal mutating func startItem() -> Void {
        self.end(line: 1)
        self.marker = String(repeating: "  ", count: max(self.listLevel - 1, 0)) + "- "
    }

    internal mutating func startList() -> Void {
        self.startParagraph()
        self.listLevel += 1
    }

    internal mutating func endList() -> Void {
        self.listLevel -= 1
        self.startParagraph()
    }

    /// Texts keep their spaces and lines until the end.
    internal mutating func startPreformatted() -> Void {
        self.end(line: 2)
        self.preformattedLevel += 1
    }

    internal mutating func endPreformatted() -> Void {
        self.preformattedLevel -= 1
        self.end(line: 2)
    }

    /// Cells of a row are separated by a bar; the first one starts its line.
    internal mutating func startCell() -> Void {
        if self.breaks == 0, self.text.isEmpty == false {
            self.needsSpace = true
            self.add("|")
            self.needsSpace = true
        }
    }

    /// Without an address only what the link says is written.
    internal mutating func startLink(to address: WebAddress?) -> Void {
        self.link = address.map { (address: $0, label: "", needsSpace: false) }
    }

    internal mutating func endLink() -> Void {
        guard let link = self.link else {
            return
        }
        self.link = nil
        // Brackets would end the label too early.
        let label = link.label.split(whereSeparator: \.isWhitespace).joined(separator: " ").replacing("[", with: "(").replacing("]", with: ")")
        if label.isEmpty == false {
            self.needsSpace = self.needsSpace == true || link.label.first?.isWhitespace == true
            self.add("[[\(link.address.url.absoluteString)][\(label)]]")
            self.needsSpace = link.label.last?.isWhitespace == true
        }
    }

    internal mutating func write(_ piece: String) -> Void {
        if var link = self.link {
            link.label += (link.needsSpace == true ? " " : "") + piece
            link.needsSpace = false
            self.link = link
        }
        else if self.preformattedLevel > 0 {
            self.add(piece)
        }
        else {
            let words = piece.split(whereSeparator: \.isWhitespace)
            self.needsSpace = self.needsSpace == true || piece.first?.isWhitespace == true
            if words.isEmpty == false {
                self.add(words.joined(separator: " "))
                self.needsSpace = piece.last?.isWhitespace == true
            }
        }
    }

    /// Adds a text after the breaks, the marker, or the space that are due.
    private mutating func add(_ piece: String) -> Void {
        if self.text.isEmpty == false {
            self.text += self.breaks > 0 ? String(repeating: "\n", count: self.breaks) : self.needsSpace == true && self.marker.isEmpty == true ? " " : ""
        }
        self.text += self.marker + piece
        self.breaks = 0
        self.needsSpace = false
        self.marker = ""
    }
}
