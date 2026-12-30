import AppKit
import PDFKit
import Testing

@testable import Internote

@MainActor
struct NotePagesTests {
    static let paper = NSSize(width: 595, height: 842)
    static let body = """
        * Reise [1/2] :sommer:
        :PROPERTIES:
        :ID:       geheim-1
        :END:
        Am *Freitag* kurz nach 17 Uhr, /endlich/. [[https://example.com/karte?q=geheim-2][Die Karte]] und [[id:geheim-3][die Notiz]].

        # geheim-4

        - [X] Jacken
        - [ ] Bücher
          - eines

        #+CAPTION: geheim-5
        #+BEGIN_SRC sh
        # kein Kommentar
        #+END_SRC
        #
        | Posten | Preis |
        |---+---|
        | Haus | 420 |

        """

    static func note(
        title: String? = "Titel", name: String = "Name", properties: String = "@Reisen · 12 words", body: String = NotePagesTests.body, preset: TypographyPreset = .standard
    )
        -> PrintedNote
    {
        return PrintedNote(title: title, name: name, properties: properties, body: body, language: "de", settings: preset.applied(to: .standard))
    }

    static func document(_ note: PrintedNote, paper: NSSize = NotePagesTests.paper) throws -> PDFDocument {
        return try #require(PDFDocument(data: NotePages(note: note, paper: paper).pdf()))
    }

    @Test func aPDFHasTheTextWithoutItsMarkup() throws {
        let document = try Self.document(Self.note())
        #expect(document.pageCount == 1)
        #expect(document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == "Name")
        let text = try #require(document.string)
        for part in [
            "Titel", "@Reisen · 12 words", "Reise [1/2] :sommer:", "Am Freitag kurz nach 17 Uhr, endlich.", "Die Karte und die Notiz.", "Jacken", "# kein Kommentar", "Posten", "420",
            "1 / 1"
        ] {
            #expect(text.contains(part) == true, "\(part)")
        }
        for part in ["geheim", "PROPERTIES", "BEGIN_SRC", "CAPTION", "[ ]", "[X]", "|", "*", "[["] {
            #expect(text.contains(part) == false, "\(part)")
        }
        // Web links can be clicked; others only work in the app.
        let links = document.page(at: 0)?.annotations.compactMap(\.url?.absoluteString)
        #expect(links == ["https://example.com/karte?q=geheim-2"])
        let bounds = try #require(document.page(at: 0)?.annotations.first?.bounds)
        #expect(document.page(at: 0)?.selection(for: bounds.insetBy(dx: 2, dy: 0))?.string?.contains("Karte") == true)
    }

    @Test func fontsComeAlong() {
        let data = NotePages(note: Self.note(preset: .book), paper: Self.paper).pdf()
        #expect(data.range(of: Data("IowanOldStyle".utf8)) != nil)
        #expect(data.range(of: Data("/FontFile".utf8)) != nil)
    }

    /// The title only shows as large as it is on the first page.
    @Test func laterPagesHaveTheNameAndEveryPageItsNumber() throws {
        let body = String(repeating: "Ein Absatz mit genug Text, um auf dem Papier mehr als eine Zeile zu füllen, und noch etwas mehr dazu, damit es zwei werden.\n\n", count: 60)
        let document = try Self.document(Self.note(body: body))
        #expect(document.pageCount > 2)
        let pages = (0 ..< document.pageCount).map { document.page(at: $0)?.string ?? "" }
        let first = try #require(pages.first)
        #expect(first.contains("Titel") == true)
        #expect(first.contains("Name") == false)
        #expect(pages.dropFirst().contains { $0.contains("Titel") } == false)
        #expect(pages.dropFirst().allSatisfy { $0.contains("Name") } == true)
        #expect(pages.enumerated().allSatisfy { $1.contains("\($0 + 1) / \(pages.count)") } == true)
        let paragraphs = pages.joined().components(separatedBy: "Ein Absatz").count - 1
        #expect(paragraphs == 60)
        // Wider paper has fewer pages.
        #expect(try Self.document(Self.note(body: body), paper: NSSize(width: 842, height: 1_191)).pageCount < document.pageCount)
    }

    /// A title and properties that need more than one page, on paper as small as a card. Everything is there once, on the paper, and in its order.
    @Test(arguments: [NSSize(width: 595, height: 842), NSSize(width: 298, height: 420), NSSize(width: 210, height: 298)], [11.0, 28.0])
    func aLongHeaderGoesOnOnTheNextPage(paper: NSSize, size: Double) throws {
        let title = "Qaa " + (0 ..< 120).map { "Wort\($0)" }.joined(separator: " ") + " Qbb"
        let properties = "@Qcc " + (0 ..< 300).map { "#tag\($0)" }.joined(separator: " ") + " #Qdd"
        var settings = TypographySettings()
        settings.customTextSize = size
        let body = "\n\nQee hier.\n\n" + String(repeating: "Mitte.\n\n", count: 30) + "Qff dort.\n"
        let note = PrintedNote(title: title, name: "Name", properties: properties, body: body, language: nil, settings: settings)
        let document = try Self.document(note, paper: paper)
        let pages = (0 ..< document.pageCount).compactMap { document.page(at: $0) }
        #expect(pages.count > 1 && pages.count < 400)
        let words = ["Qaa", "Qbb", "@Qcc", "#Qdd", "Qee", "Qff"]
        var places: [Int] = []
        for word in words {
            let found = document.findString(word, withOptions: [])
            #expect(found.count == 1, "\(word)")
            let page = try #require(found.first?.pages.first)
            let bounds = try #require(found.first).bounds(for: page)
            #expect(NSRect(origin: .zero, size: paper).contains(bounds) == true, "\(word) \(bounds)")
            places.append(document.index(for: page) * 10_000 + Int(paper.height - bounds.midY))
        }
        #expect(places == places.sorted())
        #expect(document.string?.components(separatedBy: "Mitte.").count == 31)
        #expect(pages.dropFirst().allSatisfy { $0.string?.contains("Name") == true } == true)
    }

    /// The text follows the header with a gap, whatever the header has, and without one it starts at the top.
    @Test func theTextStartsBelowWhatThereIs() throws {
        let top = { (title: String?, properties: String) throws -> CGFloat in
            let document = try Self.document(Self.note(title: title, properties: properties, body: "\n\nText\n"))
            let found = try #require(document.findString("Text", withOptions: .caseInsensitive).first)
            return Self.paper.height - found.bounds(for: try #require(found.pages.first)).maxY
        }
        let bare = try top(nil, "")
        let titled = try top("Titel", "")
        let full = try top("Titel", "@Reisen")
        #expect(bare < Self.paper.height * 0.11)
        #expect(titled > bare + 20)
        #expect(full > titled + 8)
        #expect(try top(nil, "@Reisen") < titled)
    }

    @Test func aNoteWithoutTitleOrTextHasAPage() throws {
        let empty = try Self.document(Self.note(title: nil, properties: "", body: ""))
        #expect(empty.pageCount == 1)
        #expect(empty.string?.contains("1 / 1") == true)
        #expect(try Self.document(Self.note(title: nil, properties: "", body: "Text")).string?.contains("Text") == true)
    }

    /// Where a line was taken out, no more than one blank line is left. A block that isn't closed is text to its end, and so is a drawer that isn't whole.
    @Test(arguments: [
        ("a\n\n# x\n\nb\n", "a\n\nb\n"), ("# x\n\nb\n", "b\n"), ("a\n\n\nb\n", "a\n\n\nb\n"), ("a\n  # x\nb\n", "a\nb\n"), ("#tag\n", "#tag\n"),
        ("#+begin_example\n#+end_src\n# x\n#+end_example\n# y\n", "#+end_src\n# x\n"), ("#+begin_quote\n# x\n\n\ny", "# x\n\n\ny"), (":properties:\n:A: b\n:end:\na", "a"),
        (":properties:\n:A: b\nc\n:end:\na", ":properties:\n:A: b\nc\n:end:\na")
    ])
    func linesOrgDoesNotExportAreLeftOut(source: String, expected: String) {
        #expect(Self.note(body: source).text.string == expected)
    }

    @Test func printedTextIsBlackAndSmallerThanOnTheScreen() {
        var settings = TypographySettings(textSize: .large, contrast: .soft)
        let note = { PrintedNote(title: nil, name: "", properties: "", body: "", language: nil, settings: settings).settings }
        #expect(abs(note().pointSize - 11 * 1.15) < 0.001)
        #expect(note().contrast == .strong)
        settings.customTextSize = 8
        #expect(note().pointSize == 8)
    }

    @Test func aLongNoteTakesNoTime() throws {
        let body = String(repeating: Self.body, count: 100 * 1_024 / Self.body.utf8.count)
        var pages = 0
        let duration = ContinuousClock().measure {
            pages = PDFDocument(data: NotePages(note: Self.note(body: body), paper: Self.paper).pdf())?.pageCount ?? 0
        }
        #expect(pages > 40)
        #expect(duration < .seconds(10))
    }

    // MARK: - The print dialog

    /// Another paper in the dialog has the pages made anew.
    @Test func theViewHasAPageBelowTheOther() throws {
        let body = String(repeating: "Ein Absatz.\n\n", count: 80)
        let view = NotePageView(note: Self.note(body: body), paper: Self.paper)
        #expect(view.isFlipped == true)
        #expect(view.paper() == nil)
        var range = NSRange()
        #expect(view.knowsPageRange(&range) == true)
        let count = view.pages.count
        #expect(range == NSRange(location: 1, length: count))
        #expect(count > 1)
        #expect(view.frame.size == NSSize(width: 595, height: 842 * CGFloat(count)))
        #expect(view.rectForPage(2) == NSRect(x: 0, y: 842, width: 595, height: 842))
        view.paper = { NSSize(width: 420, height: 595) }
        #expect(view.knowsPageRange(&range) == true)
        #expect(range.length > count)
        #expect(view.rectForPage(1).size == NSSize(width: 420, height: 595))
        let page = try #require(PDFDocument(data: view.dataWithPDF(inside: view.rectForPage(2))))
        #expect(page.string?.contains("2 / \(range.length)") == true)
        #expect(page.string?.contains("Titel") == false)
        #expect(NotePageView(coder: NSCoder()) == nil)
    }

    /// Into a file and without a dialog, which needs no printer.
    @Test func thePrinterRunsTheOperation() async throws {
        var started: [NSPrintOperation] = []
        let printer = NotePrinter()
        printer.start = { operation, _ in started.append(operation) }
        #expect(printer.paper == NSPrintInfo.shared.paperSize)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.orderOut(nil) }
        printer.print(Self.note(), in: window)
        let operation = try #require(started.first)
        #expect(operation.jobTitle == "Name")
        #expect(operation.printInfo.leftMargin == 0)
        #expect(operation.printPanel.options.contains(.showsPaperSize) == true)
        let folder = try TemporaryFolder()
        let file = folder.url.appending(path: "a.pdf")
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.printInfo.jobDisposition = .save
        operation.printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = file
        NotePrinter().start(operation, window)
        #expect(await waitUntil { PDFDocument(url: file)?.string?.contains("Titel") == true } == true)
    }

    @Test func theSavePanelSuggestsTheName() async throws {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let stub = SavePanelStub()
        #expect(await stub.chooser.chooseFile(named: "a/b: c", for: window) == nil)
        #expect(stub.nameFieldStringValue == "a-b- c.pdf")
        stub.url = URL(filePath: "/nowhere/a.pdf")
        #expect(await stub.chooser.chooseFile(named: "a", for: window) == stub.url)
        let panel = try #require(PDFChooser.live.makePanel() as? NSSavePanel)
        #expect(panel.allowedContentTypes == [.pdf])
        #expect(panel.canCreateDirectories == true)
    }
}
