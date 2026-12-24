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

    @Test func theVersionIsTheContentsDigest() throws {
        try self.notes.write("a.org", "12345")
        let version = try #require(self.notes.version("a.org"))
        #expect(version == NoteFiles.version(of: Data("12345".utf8)))
        // Neither the same length nor the same time stamp hides another text.
        let path = self.notes.url("a.org").path(percentEncoded: false)
        let modified = try #require(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
        try self.notes.write("a.org", "54321")
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: path)
        #expect(self.notes.version("a.org") != version)
        try self.notes.write("a.org", "12345")
        #expect(self.notes.version("a.org") == version)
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
        #expect(NoteFiles.read(url) == .content(NoteFileContent(url: url, text: "Grüße\n", version: NoteFiles.version(of: Data("Grüße\n".utf8)))))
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
        let result = await NoteFiles.write("new", to: url, expecting: self.notes.version("a.org"))
        #expect(result == .saved(NoteFiles.version(of: Data("new".utf8))))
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
        #expect(try Data(contentsOf: url) == Data([0xFF, 0x0A]))
    }

    @Test func createWritesANewFileAndNeverReplacesOne() async throws {
        let url = self.notes.url("new.org")
        guard case .created(let version) = await NoteFiles.create("first", at: url) else {
            Issue.record("expected a new file")
            return
        }
        #expect(version == self.notes.version("new.org"))
        #expect(await NoteFiles.create("second", at: url) == .exists)
        #expect(try self.notes.read("new.org") == "first")
        #expect(self.leftovers().isEmpty == true)
    }

    /// The hidden files a write should have removed.
    func leftovers() -> [String] {
        return ((try? FileManager.default.contentsOfDirectory(atPath: self.notes.url.path(percentEncoded: false))) ?? []).filter { $0.hasPrefix(".") }
    }

    /// Replaces a note of the text `old` with `new` while other apps get in between.
    func replaceOld(_ exchange: (URL, URL) -> Int32) throws -> NoteWriteResult {
        let url = try self.notes.write("a.org", "old")
        return NoteFiles.replace(url, with: "new", expecting: NoteFiles.version(of: Data("old".utf8)), exchange: exchange)
    }

    @Test func aVersionWrittenRightBeforeTheExchangeGoesBack() throws {
        var isFirst = true
        let result = try self.replaceOld { first, second in
            if isFirst == true {
                try? Data("theirs".utf8).write(to: second)
                isFirst = false
            }
            return NoteFiles.exchange(first, second)
        }
        #expect(result == .changed(try #require(NoteFiles.read(self.notes.url("a.org")).content)))
        #expect(try self.notes.read("a.org") == "theirs")
        #expect(self.leftovers().isEmpty == true)
    }

    @Test func theLatestOfSeveralForeignVersionsStays() throws {
        var foreign = ["first", "second"]
        _ = try self.replaceOld { first, second in
            if foreign.isEmpty == false {
                try? Data(foreign.removeFirst().utf8).write(to: second)
            }
            return NoteFiles.exchange(first, second)
        }
        #expect(try self.notes.read("a.org") == "second")
        #expect(self.leftovers().isEmpty == true)
    }

    @Test func aFileThatCannotBeCheckedIsKept() throws {
        // What comes out after the exchange back can't be read, so nobody knows whose text it is.
        var count = 0
        _ = try self.replaceOld { first, second in
            count += 1
            if count == 1 {
                try? Data("theirs".utf8).write(to: second)
            }
            let code = NoteFiles.exchange(first, second)
            if count == 2 {
                chmod(first.path(percentEncoded: false), 0)
            }
            return code
        }
        #expect(count == 2)
        #expect(try self.notes.read("a.org") == "theirs")
        #expect(self.leftovers().count == 1)
    }

    @Test func somethingElseAtThePlaceOfANewFileFailsTheWrite() async throws {
        let url = self.notes.url("a.org")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard case .failed(let reason) = await NoteFiles.write("mine", to: url, expecting: nil) else {
            Issue.record("expected a failure")
            return
        }
        #expect(reason == "Something else is in the place of its file.")
    }

    @Test func aForeignVersionThatCannotGoBackIsKept() throws {
        var isFirst = true
        let result = try self.replaceOld { first, second in
            guard isFirst == true else {
                return EPERM
            }
            isFirst = false
            try? Data("theirs".utf8).write(to: second)
            return NoteFiles.exchange(first, second)
        }
        #expect(result == .failed(String(cString: strerror(EPERM)) + "."))
        let kept = try #require(self.leftovers().first)
        #expect(try self.notes.read(kept) == "theirs")
    }

    @Test(arguments: [ENOTSUP, EINVAL])
    func volumesWithoutExchangeRenameAfterAnotherCheck(code: Int32) throws {
        #expect(try self.replaceOld { _, _ in code } == .saved(NoteFiles.version(of: Data("new".utf8))))
        #expect(try self.notes.read("a.org") == "new")
        let result = try self.replaceOld { _, second in
            try? Data("theirs".utf8).write(to: second)
            return code
        }
        #expect(result == .changed(try #require(NoteFiles.read(self.notes.url("a.org")).content)))
        #expect(try self.notes.read("a.org") == "theirs")
        #expect(self.leftovers().isEmpty == true)
    }

    @Test func aFileRemovedRightBeforeTheExchangeIsNotWritten() throws {
        let result = try self.replaceOld { first, second in
            try? FileManager.default.removeItem(at: second)
            return NoteFiles.exchange(first, second)
        }
        #expect(result == .removed)
        #expect(self.leftovers().isEmpty == true)
        #expect(FileManager.default.fileExists(atPath: self.notes.url("a.org").path(percentEncoded: false)) == false)
    }

    @Test func aFailedExchangeChangesNothing() throws {
        #expect(try self.replaceOld { _, _ in EPERM } == .failed(String(cString: strerror(EPERM)) + "."))
        #expect(try self.notes.read("a.org") == "old")
        #expect(self.leftovers().isEmpty == true)
    }

    @Test func aWrittenNoteKeepsItsAttributes() async throws {
        let url = try self.notes.write("a.org", "old")
        let path = url.path(percentEncoded: false)
        let created = Date(timeIntervalSince1970: 1_000_000)
        try FileManager.default.setAttributes([.posixPermissions: 0o640, .creationDate: created], ofItemAtPath: path)
        #expect(setxattr(path, "com.panjas.test", "x", 1, 0, 0) == 0)
        #expect(await NoteFiles.write("new", to: url, expecting: self.notes.version("a.org")) == .saved(NoteFiles.version(of: Data("new".utf8))))
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        #expect(attributes[.posixPermissions] as? Int == 0o640)
        #expect(attributes[.creationDate] as? Date == created)
        #expect(try #require(attributes[.modificationDate] as? Date).timeIntervalSinceNow > -60)
        #expect(getxattr(path, "com.panjas.test", nil, 0, 0, 0) == 1)
    }

    @Test func aSymbolicLinkStaysOne() async throws {
        let note = try self.notes.write("note.txt", "old")
        let link = self.notes.url("a.org")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: note)
        #expect(await NoteFiles.write("new", to: link, expecting: self.notes.version("a.org")) == .saved(NoteFiles.version(of: Data("new".utf8))))
        #expect(try self.notes.read("note.txt") == "new")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path(percentEncoded: false)).hasSuffix("note.txt") == true)
    }

    @Test func reasonsNameNoFile() {
        let denied = CocoaError(.fileWriteNoPermission, userInfo: [NSUnderlyingErrorKey: POSIXError(.EACCES), NSFilePathErrorKey: "/n/.x.internote-tmp"])
        #expect(NoteFiles.reason(denied) == "Permission denied.")
        #expect(NoteFiles.reason(CocoaError(.featureUnsupported)) == CocoaError(.featureUnsupported).localizedDescription)
    }

    @Test func aReadOnlyFolderFailsTheWrite() async throws {
        let url = try self.notes.write("a.org", "old")
        let version = self.notes.version("a.org")
        try self.notes.setPermissions(0o555)
        let result = await NoteFiles.write("new", to: url, expecting: version)
        try self.notes.setPermissions(0o755)
        guard case .failed(let reason) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(reason == "Permission denied.")
        #expect(try self.notes.read("a.org") == "old")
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
