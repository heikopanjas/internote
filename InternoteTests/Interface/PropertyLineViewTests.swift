import AppKit
import Testing

@testable import Internote

@MainActor
struct PropertyLineViewTests {
    let line = PropertyLineView(inset: 20)
    let folder: NoteFolder

    init() throws {
        self.folder = try NoteFolder()
        self.line.updateDelay = .milliseconds(20)
    }

    func note(_ url: URL?, created: Date? = nil, text: String = "Milch und Brot") -> NoteProperties {
        return NoteProperties(
            file: url.map { NoteProperties.File(url: $0, path: "tief/\($0.lastPathComponent)") }, sharing: nil, mentions: [], isEditable: true, created: created, text: text)
    }

    func text(_ date: Date) -> String {
        return date.formatted(date: .abbreviated, time: .shortened).replacing("\u{A0}", with: " ")
    }

    @Test func itShowsTheChosenValuesInOneLine() async throws {
        #expect(self.line.isHidden == true)
        self.line.shown = [.size]
        #expect(self.line.isHidden == true)
        let url = try self.folder.write("a.org", "x")
        let dates = try #require(await NoteFiles.dates(of: url))
        self.line.note = { self.note(url) }
        self.line.noteChanged(url)
        // The words aren't counted yet, but their line is there.
        #expect(self.line.isHidden == false)
        #expect(self.line.shownText == " ")
        let height = self.line.intrinsicContentSize.height
        await self.line.loadTask?.value
        #expect(self.line.shownText == "3 words")
        #expect(self.line.intrinsicContentSize.height == height)
        self.line.shown = [.created, .modified, .file, .size]
        await self.line.loadTask?.value
        #expect(self.line.shownText == "Created \(self.text(dates.created)) · Modified \(self.text(dates.modified)) · a.org · 3 words")
        self.line.note = { self.note(url, created: TestEnvironment.now) }
        self.line.shown = [.created]
        #expect(self.line.shownText == "Created \(self.text(TestEnvironment.now))")
        self.line.shown = []
        #expect(self.line.isHidden == true)
        #expect(PropertyLineView(coder: NSCoder()) == nil)
    }

    @Test func itWrapsBesideTheText() async {
        self.line.note = { self.note(URL(filePath: "/nowhere/ein-ziemlich-langer-dateiname-fuer-eine-notiz.org"), created: TestEnvironment.now) }
        self.line.shown = [.created, .file, .size]
        await self.line.loadTask?.value
        let height = self.line.intrinsicContentSize.height
        self.line.setFrameSize(NSSize(width: 240, height: 100))
        #expect(self.line.intrinsicContentSize.height > height)
        #expect(self.line.label.stringValue.contains("1 word") == false)
        #expect(self.line.label.stringValue.hasSuffix("\u{A0}· 3\u{A0}words") == true)
        #expect(self.line.label.frame.minX == 18)
        #expect(self.line.label.frame.maxX == 222)
        self.line.inset = 30
        #expect(self.line.label.frame.minX == 28)
        #expect(self.line.isFlipped == true)
    }

    /// The text goes on after it, and starts at the left in the lines below.
    @Test func theSharingComesFirst() async {
        self.line.note = { self.note(URL(filePath: "/nowhere/a.org"), created: TestEnvironment.now) }
        self.line.shown = [.created]
        #expect(self.line.sharingBadge.isHidden == true)
        let height = self.line.intrinsicContentSize.height
        self.line.shown = [.sharing, .created]
        let badge = self.line.sharingBadge
        #expect(badge.isHidden == false)
        #expect(badge.frame.minX == 20)
        #expect(self.line.shownText == " · Created \(self.text(TestEnvironment.now))")
        #expect(self.line.intrinsicContentSize.height == height)
        let indent = {
            return (self.line.label.attributedStringValue.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.firstLineHeadIndent
        }
        #expect(indent() == badge.frame.width)
        // Another word has another width.
        badge.own = .public
        let width = badge.frame.width
        badge.own = .protected
        #expect(badge.frame.width > width)
        #expect(indent() == badge.frame.width)
        self.line.shown = [.sharing]
        await self.line.loadTask?.value
        #expect(self.line.shownText == " ")
        #expect(self.line.intrinsicContentSize.height == height)
        // Nothing here changes with the text, so it isn't read again.
        self.line.noteChanged(nil)
        #expect(self.line.waitTask == nil)
    }

    /// While something changes again and again, the text isn't read, only once it stopped.
    @Test func changesAreFollowedAfterAPause() async {
        var reads = 0
        var text = "a"
        self.line.note = {
            reads += 1
            return self.note(nil, text: text)
        }
        self.line.noteChanged(nil)
        #expect(reads == 0)
        self.line.shown = [.size]
        await self.line.loadTask?.value
        #expect(reads == 1)
        self.line.updateDelay = .milliseconds(200)
        for _ in 0 ..< 20 {
            text += " a"
            self.line.noteChanged(nil)
        }
        #expect(reads == 1)
        #expect(self.line.shownText == "1 word")
        await self.line.waitTask?.value
        await self.line.loadTask?.value
        #expect(reads == 2)
        #expect(self.line.shownText == "21 words")
    }

    @Test func onlyTheLatestNoteShows() async throws {
        let first = URL(filePath: "/nowhere/a.org")
        let second = URL(filePath: "/nowhere/b.org")
        self.line.shown = [.file, .size]
        self.line.note = { self.note(first, text: String(repeating: "Milch ", count: 20_000)) }
        self.line.noteChanged(first)
        let earlier = self.line.loadTask
        self.line.note = { self.note(second, text: "Brot") }
        self.line.noteChanged(second)
        // Another note's values don't stay.
        #expect(self.line.shownText == "b.org")
        await self.line.loadTask?.value
        await earlier?.value
        #expect(self.line.shownText == "b.org · 1 word")
        self.line.note = { nil }
        self.line.noteChanged(nil)
        #expect(self.line.isHidden == true)
    }

    /// Between the title or the chips and the space at the bottom.
    @Test func theHeaderMakesRoomForIt() async throws {
        let header = NoteHeaderView(inset: 20, body: NSTextView())
        let height = {
            header.setFrameSize(NSSize(width: 600, height: header.fittingSize.height))
            header.layoutSubtreeIfNeeded()
            return header.fittingSize.height
        }
        let plain = height()
        header.propertyLine.note = { self.note(nil) }
        header.propertiesDisplay[.size] = .both
        await header.propertyLine.loadTask?.value
        #expect(header.propertyLine.shown == [.size])
        let withLine = height()
        #expect(withLine > plain + 15)
        header.show(MentionBarViewTests.tags(2))
        #expect(height() == withLine + 12 + ChipView.height(pointSize: ChipView.standardPointSize))
        #expect(header.propertyLine.frame.minY < header.mentionBar.frame.minY)
        header.inset = 40
        #expect(header.propertyLine.label.frame.minX == 38)
        header.propertiesDisplay[.mentions] = .popup
        #expect(height() == withLine)
        header.propertiesDisplay[.size] = .popup
        #expect(height() == plain)
    }
}
