import Foundation
import IntertextHost
import Testing

@testable import Internote

struct NoteFilesTests {
    let notes: NoteFolder

    init() throws {
        self.notes = try NoteFolder()
    }

    @Test(arguments: [
        ("a.org", true), ("sub/b.org", true), ("a.md", false), (".a.org", false), (".#a.org", false), ("a.org~", false),
        (".git/a.org", false), ("sub/.hidden/a.org", false)
    ])
    func notesAreOrgFilesOutsideHiddenFolders(path: String, isNote: Bool) {
        #expect(NoteFiles.isNote(self.notes.url(path), in: self.notes.url) == isNote)
    }

    @Test func theFolderItselfIsNoNote() {
        #expect(NoteFiles.isNote(URL(filePath: "/notes.org"), in: URL(filePath: "/notes.org", directoryHint: .isDirectory)) == false)
    }

    @Test func canonicalResolvesSymbolicLinksAndKeepsMissingFolders() throws {
        let link = self.notes.url.appending(path: "link", directoryHint: .isDirectory)
        let target = self.notes.url.appending(path: "target", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        #expect(NoteFiles.canonical(link).path(percentEncoded: false) == target.path(percentEncoded: false))
        let missing = URL(filePath: "/nowhere/notes", directoryHint: .isDirectory)
        #expect(NoteFiles.canonical(missing).path(percentEncoded: false) == missing.path(percentEncoded: false))
    }

    @Test(arguments: [
        ("/private/var/folders/a.org", "/var/folders/a.org"), ("/private/tmp/n/", "/tmp/n/"), ("/private/etc/x", "/etc/x"),
        ("/private/other/a.org", "/private/other/a.org"), ("/Users/me/Notes/a.org", "/Users/me/Notes/a.org")
    ])
    func normalizedDropsThePrivatePrefixOfSystemFolders(path: String, expected: String) {
        let url = URL(filePath: path, directoryHint: path.hasSuffix("/") ? .isDirectory : .notDirectory)
        #expect(NoteFiles.normalized(url).path(percentEncoded: false) == expected)
        #expect(NoteFiles.normalized(url).hasDirectoryPath == url.hasDirectoryPath)
    }

    @Test func versionCombinesModificationTimeAndSize() throws {
        let url = try self.notes.write("a.org", "12345")
        let version = try #require(NoteFiles.version(of: url))
        #expect(version.value.hasSuffix("-5") == true)
        try self.notes.write("a.org", "123456")
        #expect(NoteFiles.version(of: url) != version)
        #expect(NoteFiles.version(of: self.notes.url) == nil)
        #expect(NoteFiles.version(of: self.notes.url("missing.org")) == nil)
    }

    @Test func datesAreReadForFilesOnly() async throws {
        let url = try self.notes.write("a.org", "a")
        let dates = try #require(await NoteFiles.dates(of: url))
        #expect(dates.created <= dates.modified)
        #expect(abs(dates.modified.timeIntervalSinceNow) < 60)
        #expect(await NoteFiles.dates(of: self.notes.url("missing.org")) == nil)
        #expect(await NoteFiles.dates(of: self.notes.url) == nil)
    }

    @Test func readReturnsTextAndVersionOfUTF8Files() throws {
        let url = try self.notes.write("a.org", "Grüße\n")
        #expect(NoteFiles.read(url) == .content(NoteFileContent(url: url, text: "Grüße\n", version: try #require(NoteFiles.version(of: url)))))
    }

    @Test func readTellsMissingFromUnreadableFiles() throws {
        #expect(NoteFiles.read(self.notes.url("missing.org")) == .missing)
        #expect(NoteFiles.read(self.notes.url("missing/a.org")) == .missing)
        #expect(NoteFiles.read(self.notes.url) == .missing)
        let url = try self.notes.write("sub/a.org", "a")
        try Data([0xFF, 0xFE]).write(to: url)
        #expect(self.isUnreadable(url) == true)
        try self.notes.write("sub/a.org", "a")
        try self.notes.setPermissions(0, of: "sub/a.org")
        #expect(self.isUnreadable(url) == true)
        try self.notes.setPermissions(0, of: "sub")
        #expect(self.isUnreadable(url) == true)
        try self.notes.setPermissions(0o755, of: "sub")
    }

    func isUnreadable(_ url: URL) -> Bool {
        guard case .unreadable(let reason) = NoteFiles.read(url) else {
            return false
        }
        return reason.isEmpty == false
    }

    @Test func readingSeveralFilesMarksMissingOnes() async throws {
        let url = try self.notes.write("a.org", "a")
        let missing = self.notes.url("b.org")
        let contents = await NoteFiles.read([url, missing])
        #expect(contents[url]?.content?.text == "a")
        #expect(contents[missing] == .missing)
    }

    @Test func aFolderThatIsGoneCountsAsUnread() async {
        let folder = self.notes.url.appending(path: "missing")
        let scan = await NoteFiles.readNotes(in: folder)
        #expect(scan.contents.isEmpty == true)
        #expect(scan.isUnread(folder.appending(path: "a.org")) == true)
    }

    @Test func aScanNamesWhatItCouldNotRead() async throws {
        let url = try self.notes.write("a.org", "a")
        try self.notes.write("sub/b.org", "b")
        try Data([0xFF]).write(to: self.notes.url("binary.org"))
        try FileManager.default.createDirectory(at: self.notes.url("folder.org"), withIntermediateDirectories: true)
        try self.notes.setPermissions(0, of: "sub")
        let scan = await NoteFiles.readNotes(in: self.notes.url)
        try self.notes.setPermissions(0o755, of: "sub")
        #expect(scan.contents.map(\.url) == [url])
        #expect(["sub/b.org", "sub/deeper/c.org", "binary.org"].allSatisfy { scan.isUnread(self.notes.url($0)) } == true)
        #expect(["a.org", "subway.org", "folder.org"].contains { scan.isUnread(self.notes.url($0)) } == false)
    }

    @Test func writeReplacesTheFileAtTheExpectedVersion() async throws {
        let url = try self.notes.write("a.org", "old")
        let result = await NoteFiles.write("new", to: url, expecting: NoteFiles.version(of: url))
        #expect(result == .saved(try #require(NoteFiles.version(of: url))))
        #expect(try self.notes.read("a.org") == "new")
    }

    @Test func writeCreatesAFileThatIsExpectedToBeMissing() async throws {
        let url = self.notes.url("new.org")
        guard case .saved = await NoteFiles.write("new", to: url, expecting: nil) else {
            Issue.record("expected a save")
            return
        }
        #expect(try self.notes.read("new.org") == "new")
    }

    @Test func writeLeavesAChangedFileAlone() async throws {
        let url = try self.notes.write("a.org", "theirs")
        let result = await NoteFiles.write("mine", to: url, expecting: DiskVersion("old"))
        #expect(result == .changed(try #require(NoteFiles.read(url).content)))
        #expect(try self.notes.read("a.org") == "theirs")
    }

    @Test func writeReportsARemovedFile() async {
        let result = await NoteFiles.write("mine", to: self.notes.url("gone.org"), expecting: DiskVersion("old"))
        #expect(result == .removed)
    }

    @Test func unreadableFilesAreNeverWritten() async throws {
        let url = try self.notes.write("a.org", "")
        try Data([0xFF, 0x0A]).write(to: url)
        guard case .failed = await NoteFiles.write("mine", to: url, expecting: DiskVersion("old")) else {
            Issue.record("expected a failure")
            return
        }
        guard case .failed = await NoteFiles.apply(ClosedFileEdit(file: url, expectedVersion: nil, replacements: [])) else {
            Issue.record("expected a failure")
            return
        }
        #expect(try Data(contentsOf: url) == Data([0xFF, 0x0A]))
    }

    @Test func createWritesANewFileAndNeverReplacesOne() async throws {
        let url = self.notes.url("new.org")
        guard case .created(let version) = await NoteFiles.create("first", at: url) else {
            Issue.record("expected a new file")
            return
        }
        #expect(version == NoteFiles.version(of: url))
        #expect(await NoteFiles.create("second", at: url) == .exists)
        #expect(try self.notes.read("new.org") == "first")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: self.notes.url.path(percentEncoded: false)).filter { $0.hasPrefix(".") }
        #expect(leftovers.isEmpty == true)
    }

    @Test func createReportsFailures() async throws {
        guard case .failed = await NoteFiles.create("x", at: self.notes.url("missing-folder/a.org")) else {
            Issue.record("expected the temporary file to fail")
            return
        }
        guard case .failed(let reason) = await NoteFiles.create("x", at: self.notes.url(String(repeating: "n", count: 300) + ".org")) else {
            Issue.record("expected the rename to fail")
            return
        }
        #expect(reason.isEmpty == false)
    }

    @Test func writeReportsFailures() async throws {
        let url = self.notes.url("missing-folder/a.org")
        guard case .failed(let reason) = await NoteFiles.write("mine", to: url, expecting: nil) else {
            Issue.record("expected a failure")
            return
        }
        #expect(reason.isEmpty == false)
    }
}
