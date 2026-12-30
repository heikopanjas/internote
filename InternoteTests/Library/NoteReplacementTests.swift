import Foundation
import IntertextHost
import Synchronization
import Testing

@testable import Internote

/// Saving a note while other apps write it: whatever they write stays, in its place or as a copy that is named.
struct NoteReplacementTests {
    /// Counts the calls of a closure.
    final class Counter: Sendable {
        private let count = Mutex(0)

        /// How often this was called before.
        func next() -> Int {
            return self.count.withLock { count in
                count += 1
                return count - 1
            }
        }
    }

    let notes: NoteFolder
    let recovery: TemporaryFolder

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
    }

    var kept: URL {
        return self.recovery.url.appending(path: "Displaced", directoryHint: .isDirectory)
    }

    /// Replaces a note of the text `old` with `new`.
    func replaceOld(_ moves: FileMoves) throws -> NoteWriteResult {
        let url = try self.notes.write("a.org", "old")
        return NoteFiles.replace(url, with: "new", expecting: NoteFiles.version(of: Data("old".utf8)), keepingIn: self.kept, moves: moves)
    }

    /// Lets another app write the next of `texts` right before each exchange, as a file of its own that takes the note's name.
    static func contested(_ texts: [String], exchange: @escaping @Sendable (URL, URL) -> Int32 = FileMoves.live.exchange) -> FileMoves {
        let rest = Mutex(texts)
        return FileMoves(exchange: { first, second in
            if let text = rest.withLock({ $0.isEmpty == true ? nil : $0.removeFirst() }) {
                try? Data(text.utf8).write(to: second, options: .atomic)
            }
            return exchange(first, second)
        })
    }

    /// The names in the notes folder.
    func files() throws -> [String] {
        return try FileManager.default.contentsOfDirectory(atPath: self.notes.url.path(percentEncoded: false)).sorted()
    }

    /// What is at the note's place, and the texts of the copies.
    func texts() throws -> (note: String, copies: [String]) {
        let copies = (try? FileManager.default.contentsOfDirectory(at: self.kept, includingPropertiesForKeys: nil)) ?? []
        return (try self.notes.read("a.org"), try copies.map { try String(contentsOf: $0, encoding: .utf8) })
    }

    @Test func aVersionWrittenRightBeforeTheExchangeGoesBack() throws {
        let result = try self.replaceOld(Self.contested(["theirs"]))
        #expect(result == .changed(try #require(NoteFiles.read(self.notes.url("a.org")).content)))
        #expect(try self.texts() == ("theirs", []))
        #expect(try self.files() == ["a.org"])
    }

    /// The third version used to be deleted: it came out of an exchange after its place had been checked.
    @Test(arguments: [["first", "second"], ["first", "second", "third"]])
    func theLatestVersionSurvivesSeveralWriters(foreign: [String]) throws {
        let result = try self.replaceOld(Self.contested(foreign))
        guard case .interrupted(.changed(let content), let copy) = result else {
            Issue.record("expected a version that is kept")
            return
        }
        #expect(content.text == "first")
        #expect(try self.texts() == ("first", ["second"]))
        #expect(copy.deletingLastPathComponent().standardizedFileURL == self.kept.standardizedFileURL)
        #expect(copy.lastPathComponent.wholeMatch(of: /a-[0-9A-F]{8}\.org/) != nil)
        #expect(try String(contentsOf: copy, encoding: .utf8) == "second")
        #expect(try self.files() == ["a.org"])
    }

    @Test func aForeignVersionThatCannotGoBackIsKept() throws {
        let counter = Counter()
        let result = try self.replaceOld(
            Self.contested(["theirs"]) { first, second in
                return counter.next() == 0 ? FileMoves.live.exchange(first, second) : EPERM
            })
        // The note has the app's text, and the version of the other app is the copy.
        guard case .interrupted(.changed(let content), _) = result else {
            Issue.record("expected a version that is kept")
            return
        }
        #expect(content.text == "new")
        #expect(try self.texts() == ("new", ["theirs"]))
        #expect(try self.files() == ["a.org"])
    }

    /// Nobody can say whose text it is when it can't be read, so it isn't deleted either.
    @Test func aFileThatCannotBeCheckedIsKept() throws {
        let counter = Counter()
        let result = try self.replaceOld(
            Self.contested(["theirs"]) { first, second in
                let code = FileMoves.live.exchange(first, second)
                if counter.next() == 1 {
                    chmod(first.path(percentEncoded: false), 0)
                }
                return code
            })
        guard case .interrupted(.changed(let content), let copy) = result else {
            Issue.record("expected a version that is kept")
            return
        }
        #expect(content.text == "theirs")
        chmod(copy.path(percentEncoded: false), 0o644)
        #expect(try self.texts() == ("theirs", ["new"]))
    }

    @Test func aVersionThatCannotBeMovedStaysWhereItIs() throws {
        // There is a file in the place of the folder for the copies.
        try Data().write(to: self.kept)
        let result = try self.replaceOld(Self.contested(["first", "second"]))
        guard case .interrupted(_, let copy) = result else {
            Issue.record("expected a version that is kept")
            return
        }
        #expect(copy.deletingLastPathComponent().standardizedFileURL == self.notes.url.standardizedFileURL)
        #expect(try String(contentsOf: copy, encoding: .utf8) == "second")
        #expect(try self.notes.read("a.org") == "first")
    }

    @Test func aFileRemovedRightBeforeTheExchangeIsNotWritten() throws {
        let result = try self.replaceOld(
            FileMoves(exchange: { first, second in
                try? FileManager.default.removeItem(at: second)
                return FileMoves.live.exchange(first, second)
            }))
        #expect(result == .removed)
        #expect(try self.files().isEmpty == true)
    }

    @Test func aFailedExchangeChangesNothing() throws {
        #expect(try self.replaceOld(FileMoves(exchange: { _, _ in EPERM })) == .failed(String(cString: strerror(EPERM)) + "."))
        #expect(try self.texts() == ("old", []))
        #expect(try self.files() == ["a.org"])
    }

    // MARK: - What else belongs to a file

    /// Without its tags and access rights the new file would be less than the old one, so that one stays as it is.
    @Test func aFailedCopyOfTheMetadataStopsTheSave() throws {
        let moves = FileMoves(
            exchange: { _, _ in
                Issue.record("nothing may be exchanged")
                return 0
            },
            copyMetadata: { _, _ in ENOSPC })
        #expect(try self.replaceOld(moves) == .failed("No space left on device."))
        #expect(try self.notes.read("a.org") == "old")
        #expect(try self.files() == ["a.org"])
    }

    @Test func copyingMetadataSaysWhatWentWrong() throws {
        let file = try self.notes.write("a.org", "old")
        #expect(FileMoves.live.copyMetadata(self.notes.url("missing.org"), file) == ENOENT)
        #expect(FileMoves.live.copyMetadata(file, try self.notes.write("b.org", "new")) == 0)
    }

    @Test func accessControlListsStay() throws {
        let url = try self.notes.write("a.org", "old")
        let path = url.path(percentEncoded: false)
        let list = try #require(acl_from_text("!#acl 1\ngroup:ABCDEFAB-CDEF-ABCD-EFAB-CDEF0000000C:everyone:12:allow:read\n"))
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        try #require(acl_set_file(path, ACL_TYPE_EXTENDED, list) == 0)
        let before = try #require(Self.accessControlList(of: path))
        #expect(NoteFiles.replace(url, with: "new", expecting: NoteFiles.version(of: Data("old".utf8)), keepingIn: self.kept) == .saved(NoteFiles.version(of: Data("new".utf8))))
        #expect(try self.notes.read("a.org") == "new")
        #expect(Self.accessControlList(of: path) == before)
    }

    static func accessControlList(of path: String) -> String? {
        guard let list = acl_get_file(path, ACL_TYPE_EXTENDED) else {
            return nil
        }
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        guard let text = acl_to_text(list, nil) else {
            return nil
        }
        defer { acl_free(text) }
        return String(cString: text)
    }

    // MARK: - Volumes that can't exchange names

    /// Lets `write` happen each time a file is about to take a free name, with how often that happened before.
    static func steps(_ code: Int32 = ENOTSUP, before write: @escaping @Sendable (Int, URL) -> Int32? = { _, _ in nil }) -> FileMoves {
        let counter = Counter()
        return FileMoves(
            exchange: { _, _ in code },
            place: { file, url in
                return write(counter.next(), url) ?? FileMoves.live.place(file, url)
            })
    }

    @Test(arguments: [ENOTSUP, EINVAL])
    func theOldFileStepsAside(code: Int32) throws {
        #expect(try self.replaceOld(Self.steps(code)) == .saved(NoteFiles.version(of: Data("new".utf8))))
        #expect(try self.texts() == ("new", []))
        #expect(try self.files() == ["a.org"])
    }

    @Test func aVersionWrittenBeforeTheOldFileStepsAsideGoesBack() throws {
        let result = try self.replaceOld(Self.contested(["theirs"]) { _, _ in ENOTSUP })
        #expect(result == .changed(try #require(NoteFiles.read(self.notes.url("a.org")).content)))
        #expect(try self.texts() == ("theirs", []))
        #expect(try self.files() == ["a.org"])
    }

    @Test func aVersionThatTakesTheFreePlaceStays() throws {
        let result = try self.replaceOld(
            Self.steps { _, url in
                try? Data("theirs".utf8).write(to: url, options: .atomic)
                return nil
            })
        #expect(result == .changed(try #require(NoteFiles.read(self.notes.url("a.org")).content)))
        #expect(try self.texts() == ("theirs", []))
        #expect(try self.files() == ["a.org"])
    }

    @Test func ofTwoVersionsOneIsKept() throws {
        var moves = Self.steps { _, url in
            try? Data("second".utf8).write(to: url, options: .atomic)
            return nil
        }
        moves.exchange = Self.contested(["first"]) { _, _ in ENOTSUP }.exchange
        guard case .interrupted(.changed(let content), _) = try self.replaceOld(moves) else {
            Issue.record("expected a version that is kept")
            return
        }
        #expect(content.text == "second")
        #expect(try self.texts() == ("second", ["first"]))
        #expect(try self.files() == ["a.org"])
    }

    @Test func aRefusedNewFileLeavesTheOldOne() throws {
        let result = try self.replaceOld(Self.steps { index, _ in index == 0 ? EIO : nil })
        #expect(result == .failed(String(cString: strerror(EIO)) + "."))
        #expect(try self.texts() == ("old", []))
        #expect(try self.files() == ["a.org"])
    }

    @Test func aFileThatIsGoneCantStepAside() throws {
        let result = try self.replaceOld(
            FileMoves(exchange: { _, second in
                try? FileManager.default.removeItem(at: second)
                return ENOTSUP
            }))
        #expect(result == .removed)
        #expect(try self.files().isEmpty == true)
    }

    /// As on exFAT, where no file can be renamed to a free name in one step.
    @Test func aFreeNameIsClaimedFirst() throws {
        let file = try self.notes.write("a", "new")
        let url = self.notes.url("a.org")
        let place = { FileMoves.place(file, at: url, renaming: { _, _ in ENOTSUP }) }
        #expect(place() == 0)
        #expect(try self.notes.read("a.org") == "new")
        try self.notes.write("a", "newer")
        #expect(place() == EEXIST)
        #expect(try self.notes.read("a.org") == "new")
        #expect(try self.notes.read("a") == "newer")
        // Without a file there is nothing to place, and the claim goes.
        try self.notes.remove("a")
        try self.notes.remove("a.org")
        #expect(place() == ENOENT)
        #expect(try self.files().isEmpty == true)
    }

    @Test func theVolumeIsAskedWhetherItCanExchange() {
        let missing = URL(filePath: "/missing/a.org")
        #expect(FileMoves.live.exchange(missing, missing) == ENOTSUP)
    }
}
