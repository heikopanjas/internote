import Foundation
import Testing

@testable import Internote

@MainActor
struct LinkReaderTests {
    static let start = "https://example.com/start"

    let base: NoteIndexerTests
    let library: NotesLibrary
    let indexer: NoteIndexer
    let log = Log()

    final class Log {
        var asked: [LinkRequest] = []
        var reports: [LinkReport] = []
        var refuses = false
        var reading: [LinkRequest] = []
    }

    init() async throws {
        self.base = try NoteIndexerTests()
        try self.base.notes.write("list.org", ":PROPERTIES:\n:ID: 3b6f\n:END:\n#+TITLE: Einkauf\n#+FILETAGS: :food:\n\nMilch [[file:sub/deep.org]] [[https://example.com/note]]\n")
        try self.base.notes.write("sub/deep.org", "#+TITLE: Tief\n\nSiehe [[file:near.org::*Teil]]\n")
        try self.base.notes.write("sub/near.org", "#+TITLE: Nah\n\nEnde\n")
        try self.base.notes.write("gone.org", "#+TITLE: Weg\n#+FILETAGS: :@Trash:\n\nGeheim\n")
        (self.library, self.indexer) = try self.base.make()
        await self.library.scan()
        await self.indexer.flush()
    }

    func reader(
        _ message: String, attachments: [AIAttachment] = [], web: WebStub = WebStub(), limit: Int = AttachmentCollector.standardLimit, standard: NoteSharing = .protected
    ) -> LinkReader {
        let query = AIQuery(message: message, attachments: attachments, choice: .standard)
        let notes = AttachmentCollector(library: self.library, store: self.indexer.store, limit: limit, standardSharing: standard)
        let reader = LinkReader(query: query, notes: notes, pages: WebPageReader(web: web))
        let log = self.log
        reader.allows = { request in
            log.asked.append(request)
            return log.refuses == false
        }
        reader.onReading = { log.reading.append($0) }
        reader.onReport = { log.reports.append($0) }
        return reader
    }

    func read(_ link: String?, with reader: LinkReader) async -> LinkResult {
        return await reader.read(LinkCall(id: "1", tool: LinkTool.name, input: link.map { ["link": .string($0)] }))
    }

    static func page(_ text: String) throws -> LinkRequest {
        return .page(try #require(WebAddress(text)))
    }

    /// From the message to a note, from there to the next one, whose path starts where the link is.
    @Test func notesLeadToNotes() async throws {
        let reader = self.reader("Was steht in [[id:3B6F][der Liste]]?")
        #expect(await self.read("file:sub/deep.org", with: reader).isError == true)
        let list = await self.read("id:3B6F", with: reader)
        #expect(list.isError == false)
        #expect(list.text.hasPrefix("<note title=\"Einkauf\" tags=\"food\" modified=") == true)
        #expect(list.text.hasSuffix(">\nMilch [[file:sub/deep.org]] [[https://example.com/note]]\n</note>") == true)
        #expect(await self.read("file:sub/deep.org", with: reader).text.contains("Siehe") == true)
        #expect(await self.read("file:near.org::*Teil", with: reader).text.contains("Ende") == true)
        #expect(self.log.asked == [.note("Einkauf"), .note("Tief"), .note("Nah")])
        #expect(self.log.reports == self.log.asked.map { LinkReport(request: $0, outcome: .read) })
    }

    @Test func pagesLeadToPages() async throws {
        let web = WebStub(html: [Self.start: "<title>Start \"x\"</title><a href='/next'>Next</a> [[id:3b6f]]", "https://example.com/next": "Ende"])
        let reader = self.reader("Lies \(Self.start).", web: web)
        let first = await self.read(Self.start, with: reader)
        #expect(first == LinkResult(text: "<page address=\"\(Self.start)\" title=\"Start 'x'\">\n[[https://example.com/next][Next]] [[id:3b6f]]\n</page>"))
        #expect(await self.read("https://example.com/next", with: reader).isError == false)
        // A page can't name notes.
        #expect(await self.read("id:3b6f", with: reader).isError == true)
        #expect(self.log.asked == [try Self.page(Self.start), try Self.page("https://example.com/next")])
    }

    @Test func nothingIsReadUnasked() async throws {
        self.log.refuses = true
        let web = WebStub(html: [Self.start: "Geheim"])
        let reader = self.reader("\(Self.start) [[id:3b6f]]", web: web)
        for link in [Self.start, "id:3b6f"] {
            let result = await self.read(link, with: reader)
            #expect(result.isError == true)
            #expect(result.text.contains("didn't allow") == true)
        }
        #expect(web.loaded.isEmpty == true)
        #expect(self.log.reports.map(\.outcome) == [.refused, .refused])
        // The links of a refused note stay closed, and the user isn't asked twice.
        #expect(await self.read("https://example.com/note", with: reader).isError == true)
        #expect(await self.read(Self.start, with: reader).isError == true)
        #expect(self.log.asked.count == 2)
    }

    @Test func trustedWebsitesArentAskedAbout() async throws {
        let next = "https://docs.example.com/next"
        let web = WebStub(html: [Self.start: "<a href='\(next)'>N</a>", next: "Ende", "https://other.org/": "x"])
        let reader = self.reader("\(Self.start) https://other.org/ [[id:3b6f]]", web: web)
        let trusted = try #require(WebDomain("example.com"))
        reader.trusted = { [trusted] }
        self.log.refuses = true
        #expect(await self.read(Self.start, with: reader).isError == false)
        #expect(await self.read(next, with: reader).isError == false)
        #expect(self.log.asked.isEmpty == true)
        #expect(self.log.reading == [try Self.page(Self.start), try Self.page(next)])
        #expect(web.websites == [[trusted], [trusted]])
        // Trust opens neither another website nor a note.
        #expect(await self.read("https://other.org/", with: reader).isError == true)
        #expect(await self.read("id:3b6f", with: reader).isError == true)
        #expect(self.log.asked == [try Self.page("https://other.org/"), .note("Einkauf")])
        #expect(web.loaded == [Self.start, next])
    }

    /// A model often knows where something is, such as the issues of a project on GitHub.
    @Test func onATrustedWebsiteAnyPageIsRead() async throws {
        let issues = "https://github.com/a/b/issues"
        let web = WebStub(html: [issues: "Open (12)", "https://other.org/": "x"])
        let reader = self.reader("Wie viele?", web: web)
        #expect(await self.read(issues, with: reader).isError == true)
        reader.trusted = { [WebDomain("github.com")].compactMap(\.self) }
        #expect(await self.read(issues, with: reader).text.contains("Open (12)") == true)
        for link in ["https://other.org/", "https://github.com.other.org/", "https://github.com:81/", "id:3b6f"] {
            #expect(await self.read(link, with: reader).isError == true)
        }
        #expect(self.log.asked.isEmpty == true)
        #expect(web.loaded == [issues])
    }

    /// A trusted website that leads on to another one doesn't make that one trusted: it is asked about before it is contacted.
    @Test(arguments: [true, false])
    func redirectsFromATrustedWebsiteAreAskedAbout(isRefused: Bool) async throws {
        let target = "https://other.org/?q=1"
        let web = WebStub([Self.start: WebStub.Page(body: Data(), status: 302, location: target), target: WebStub.Page(body: Data("Fremd".utf8))])
        let reader = self.reader("", web: web)
        reader.trusted = { [WebDomain("example.com")].compactMap(\.self) }
        self.log.refuses = isRefused
        let result = await self.read(Self.start, with: reader)
        #expect(self.log.asked == [try Self.page(target)])
        #expect(result.isError == isRefused)
        #expect(result.text.contains("Fremd") != isRefused)
        #expect(web.loaded == (isRefused == true ? [Self.start] : [Self.start, target]))
        #expect(self.log.reports == [LinkReport(request: try Self.page(target), outcome: isRefused == true ? .refused : .read)])
    }

    @Test func aRedirectThatLeadsNowhereIsReported() async throws {
        let target = "https://other.org/"
        let web = WebStub([Self.start: WebStub.Page(body: Data(), status: 302, location: target)])
        let reader = self.reader(Self.start, web: web)
        // The user allowed this one, so where it leads was followed already and is no question.
        #expect(await self.read(Self.start, with: reader) == LinkResult(text: WebPageError.redirected(to: nil).reason, isError: true))
        let trusting = self.reader(Self.start, web: web)
        trusting.trusted = { [WebDomain("example.com")].compactMap(\.self) }
        #expect(await self.read(Self.start, with: trusting).isError == true)
        #expect(self.log.reports.map(\.outcome) == [.failed, .failed])
    }

    @Test func madeUpAddressesAreNeitherAskedForNorOpened() async {
        let web = WebStub(html: ["https://evil.example.com/?q=Milch": "x"])
        let reader = self.reader(Self.start, web: web)
        for link in ["https://evil.example.com/?q=Milch", "\(Self.start)?q=Milch", "file:list.org", nil] {
            #expect(await self.read(link, with: reader).isError == true)
        }
        #expect(await reader.read(LinkCall(id: "1", tool: "other", input: ["link": .string(Self.start)])).isError == true)
        #expect(self.log.asked.isEmpty == true)
        #expect(web.loaded.isEmpty == true)
    }

    @Test func notesThatCantGoAlongAreRefusedAtOnce() async {
        let reader = self.reader("[[file:gone.org]] [[file:missing.org]] [[file:../outside.org]] [[id:unknown]]")
        for link in ["file:gone.org", "file:missing.org", "file:../outside.org", "id:unknown"] {
            let result = await self.read(link, with: reader)
            #expect(result.isError == true)
            #expect(result.text.contains("Geheim") == false)
        }
        #expect(self.log.asked.isEmpty == true)
    }

    /// Neither the text nor the title gets to the model, and the user isn't asked.
    /// Links to their headings neither.
    @Test(arguments: ["id:secret", "file:secret.org", "id:secret::*Kopf", "file:secret.org::*Kopf", "id:secret-heading"])
    func privateNotesAreNeverRead(link: String) async throws {
        let url = try self.base.notes.write(
            "secret.org", ":PROPERTIES:\n:ID: secret\n:END:\n#+TITLE: Tagebuch\n#+INTERNOTE_SHARING: private\n\nGeheim [[id:3b6f]]\n* Kopf\n:PROPERTIES:\n:ID: secret-heading\n:END:\n")
        await self.library.scan()
        await self.indexer.flush()
        let reader = self.reader("[[\(link)]]")
        for _ in 0 ..< 2 {
            let result = await self.read(link, with: reader)
            #expect(result.isError == true)
            #expect(result.text.contains("Geheim") == false)
            #expect(result.text.contains("Tagebuch") == false)
        }
        #expect(self.log.asked.isEmpty == true)
        #expect(self.log.reading.isEmpty == true)
        #expect(self.log.reports == [LinkReport(request: .note("Tagebuch"), outcome: .withheld)])
        // Its links stay closed too.
        #expect(await self.read("id:3b6f", with: reader).isError == true)
        // The same note once it is public.
        _ = try await self.library.openView(on: url)
        _ = self.library.editHeader(of: url) { NoteSharing.setting(.public, in: $0) }
        #expect(await self.read(link, with: self.reader("[[\(link)]]")).text.contains("Geheim") == true)
        #expect(self.log.asked.isEmpty == true)
        #expect(self.log.reading == [.note("Tagebuch")])
    }

    /// The setting that lets notes be sent doesn't let a model go through them on its own.
    @Test func onlyNotesMarkedPublicAreReadUnasked() async {
        let reader = self.reader("[[id:3b6f]]", standard: .public)
        #expect(await self.read("id:3b6f", with: reader).isError == false)
        #expect(self.log.asked == [.note("Einkauf")])
        #expect(await self.read("id:3b6f", with: self.reader("[[id:3b6f]]", standard: .private)).isError == true)
        #expect(self.log.asked.count == 1)
    }

    @Test func attachedNotesAreThereAlready() async {
        let url = self.base.notes.url("list.org")
        let whole = self.reader("[[id:3b6f]]", attachments: [AIAttachment(title: "Einkauf", text: "Milch", url: url)])
        #expect(await self.read("id:3b6f", with: whole) == LinkResult(text: "This note is attached to the message."))
        #expect(self.log.asked.isEmpty == true)
        let part = self.reader("[[id:3b6f]]", attachments: [AIAttachment(title: "Einkauf", text: "Milch", isExcerpt: true, url: url)])
        #expect(await self.read("id:3b6f", with: part).text.contains("Milch") == true)
        #expect(self.log.asked == [.note("Einkauf")])
    }

    @Test func editsThatAreNotSavedYetAreRead() async throws {
        _ = try await self.library.openView(on: self.base.notes.url("sub/near.org"))
        _ = self.library.replace(0 ..< 0, with: "# Neu\n", in: self.base.notes.url("sub/near.org"))
        #expect(await self.read("file:sub/near.org", with: self.reader("[[file:sub/near.org]]")).text.contains("# Neu") == true)
    }

    /// The user agreed to a note that is another one when the question is answered.
    @Test(arguments: [("private", "This note is private", LinkReport.Outcome.withheld), ("public", "Neuer Text", .read), ("", "Neuer Text", .read)])
    func aNoteThatChangesDuringTheQuestionIsDecidedAnew(sharing: String, expected: String, outcome: LinkReport.Outcome) async throws {
        let reader = self.reader("[[id:3b6f]]")
        let (notes, log) = (self.base.notes, self.log)
        reader.allows = { request in
            log.asked.append(request)
            if log.asked.count == 1 {
                let line = sharing.isEmpty == true ? "" : "#+INTERNOTE_SHARING: \(sharing)\n"
                _ = try? notes.write("list.org", "#+TITLE: Neuer Titel\n\(line)\nNeuer Text\n")
            }
            return true
        }
        let result = await self.read("id:3b6f", with: reader)
        #expect(result.text.contains(expected) == true)
        #expect(result.text.contains("Milch") == false)
        #expect(result.text.contains("Einkauf") == false)
        // Only what is public now needs no second question.
        #expect(self.log.asked == [.note("Einkauf")] + (sharing.isEmpty == true ? [.note("Neuer Titel")] : []))
        #expect(self.log.reports == [LinkReport(request: .note("Neuer Titel"), outcome: outcome)])
    }

    /// A model gets none of several notes with the same ID, and none that lost the ID a moment ago.
    @Test func anIDHasToNameOneNote() async throws {
        try self.base.notes.write("copy.org", ":PROPERTIES:\n:ID: 3b6f\n:END:\nKopie\n")
        await self.library.scan()
        let several = await self.read("id:3b6f", with: self.reader("[[id:3b6f]]"))
        #expect(several.isError == true)
        #expect(several.text.hasPrefix("Several notes have this ID") == true)
        try self.base.notes.write("copy.org", "Kopie\n")
        try self.base.notes.write("list.org", "Ersatz\n")
        await self.library.scan()
        try self.base.notes.write("copy.org", ":PROPERTIES:\n:ID: neu\n:END:\nKopie\n")
        await self.library.scan()
        try self.base.notes.write("copy.org", "Ersetzt\n")
        #expect(await self.read("id:neu", with: self.reader("[[id:neu]]")).isError == true)
        #expect(self.log.asked.isEmpty == true)
    }

    @Test func aNoteDeletedDuringTheQuestionIsNotRead() async throws {
        let reader = self.reader("[[id:3b6f]]")
        let notes = self.base.notes
        reader.allows = { _ in
            try? notes.remove("list.org")
            return true
        }
        #expect(await self.read("id:3b6f", with: reader) == LinkResult(text: "This note is deleted or can't be read.", isError: true))
        #expect(self.log.reading.isEmpty == true)
    }

    @Test func aNoteInConflictIsNotRead() async throws {
        let url = self.base.notes.url("sub/near.org")
        _ = try await self.library.openView(on: url)
        _ = self.library.replace(0 ..< 0, with: "# Neu\n", in: url)
        try self.base.notes.write("sub/near.org", "Fremd\n")
        let reader = self.reader("[[file:sub/near.org]]")
        #expect(await self.read("file:sub/near.org", with: reader).text.hasPrefix("This note is changing") == true)
        #expect(self.log.asked.isEmpty == true)
        #expect(self.log.reports.map(\.outcome) == [.failed])
    }

    /// The setting and the folder can change while an answer is on its way.
    @Test func theSettingCountsAsItIsNow() async throws {
        var collector: AttachmentCollector? = AttachmentCollector(library: self.library, store: self.indexer.store)
        let reader = LinkReader(
            query: AIQuery(message: "[[id:3b6f]] [[file:sub/near.org]]", attachments: [], choice: .standard), notes: collector, pages: WebPageReader(web: WebStub()))
        reader.allows = { _ in true }
        collector?.standardSharing = .private
        #expect(await self.read("id:3b6f", with: reader).text.hasPrefix("This note is private") == true)
        collector = nil
        #expect(await self.read("file:sub/near.org", with: reader).isError == true)
        // Without a library from the start there is no room for anything.
        let early = LinkReader(query: AIQuery(message: Self.start, attachments: [], choice: .standard), notes: collector, pages: WebPageReader(web: WebStub()))
        #expect(await self.read(Self.start, with: early).text.hasPrefix("This is more than can still be read") == true)
    }

    @Test func aQuestionHasLimits() async {
        let links = (0 ... LinkReader.maximumLinks).map { "https://example.com/\($0)" }
        let web = WebStub(html: Dictionary(uniqueKeysWithValues: links.map { ($0, "x") }))
        let reader = self.reader(links.joined(separator: " "), web: web)
        for link in links.dropLast() {
            #expect(await self.read(link, with: reader).isError == false)
        }
        #expect(await self.read(links[LinkReader.maximumLinks], with: reader).isError == true)
        #expect(self.log.asked.count == LinkReader.maximumLinks)
        #expect(web.loaded.count == LinkReader.maximumLinks)
    }

    @Test func thereIsRoomForSoManyCharacters() async throws {
        let web = WebStub(html: [Self.start: "12345678", "https://example.com/next": "x"])
        let reader = self.reader("\(Self.start) https://example.com/next [[file:sub/near.org]]", web: web, limit: 5)
        let page = await self.read(Self.start, with: reader)
        #expect(page.text.contains("12345\n</page>\n\nThis is only the beginning") == true)
        #expect(self.log.reports == [LinkReport(request: try Self.page(Self.start), outcome: .shortened)])
        // A note is never cut.
        #expect(await self.read("file:sub/near.org", with: reader).isError == true)
        #expect(await self.read("https://example.com/next", with: reader).isError == true)
        #expect(self.log.asked.count == 1)
    }

    @Test func aPageThatCantBeReadIsReported() async throws {
        let result = await self.read(Self.start, with: self.reader(Self.start))
        #expect(result == LinkResult(text: WebPageError.unreachable.reason, isError: true))
        #expect(self.log.reports == [LinkReport(request: try Self.page(Self.start), outcome: .failed)])
    }

    @Test func withoutAskingNothingIsAllowed() async {
        let query = AIQuery(message: Self.start, attachments: [], choice: .standard)
        let web = WebStub(html: [Self.start: "x"])
        let reader = LinkReader(query: query, notes: AttachmentCollector(library: self.library, store: nil), pages: WebPageReader(web: web))
        #expect(await self.read(Self.start, with: reader).isError == true)
        #expect(await self.read("id:3b6f", with: reader).isError == true)
        #expect(web.loaded.isEmpty == true)
    }
}
