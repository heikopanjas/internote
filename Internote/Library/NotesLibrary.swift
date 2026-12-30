import Foundation
import IntertextCore
import IntertextEditor
import IntertextHost
import IntertextIndex
import IntertextNormalize
import IntertextOrg
import IntertextText
import IntertextWorkspace

/// The Intertext host for one notes folder: it owns the `LiveWorkspace`, reads and writes the org files, follows the folder with
/// FSEvents, saves edits, and keeps recovery records.
///
/// The workspace has one root, `notes`. Disk access runs off the main actor and hands texts and disk versions back here, so the
/// workspace applies every request in order. A note is opened in the workspace only for editing; notes the app never edits are
/// never written. Changing the notes folder means shutting this library down and starting a new one.
@MainActor
internal final class NotesLibrary {
    internal static let rootName = "notes"

    internal let folder: URL
    internal private(set) var live: LiveWorkspace
    internal var onEvent: (LibraryEvent) -> Void = { _ in }

    private let configuration: LibraryConfiguration
    private let recovery: RecoveryStore
    private var watcher: FileWatcher?
    private var watchTask: Task<Void, Never>?
    private var saveTimers: [URL: Task<Void, Never>] = [:]
    private var recordTimers: [URL: Task<Void, Never>] = [:]
    /// The unsaved texts an earlier session left, until their notes are opened.
    private var unsettled: [URL: RecoveryRecord] = [:]
    /// Reads the unsaved texts, once and before the first note opens.
    private lazy var recordsTask = Task { @MainActor in
        for record in await self.recovery.records() where self.live.fileKey(for: record.document) != nil {
            self.unsettled[record.document.standardizedFileURL] = record
        }
    }
    /// Whether the library is about to be shut down and takes no more changes; see `close(asking:)`.
    internal private(set) var isClosed = false
    /// The notes that were edited again while they were saved, so the index doesn't have the saved text yet.
    private var unannounced: Set<URL> = []
    /// What the last scan couldn't read.
    private var lastScan = NoteFolderScan()
    /// The notes whose file is being read or written, each with who waits for its turn, in order.
    private var turns: [URL: [CheckedContinuation<Void, Never>]] = [:]
    /// How many turns there were, and the last one of each note, so a scan knows what changed while it read the folder.
    private var turnCount = 0
    private var lastTurns: [URL: Int] = [:]
    /// The dates each note's file had when it was read last. They can change without the text.
    private var fileDates: [URL: NoteFileDates] = [:]

    internal init(folder: URL, configuration: LibraryConfiguration) {
        self.folder = NoteFiles.canonical(folder)
        self.configuration = configuration
        self.recovery = RecoveryStore(directory: configuration.recoveryDirectory)
        self.live = LiveWorkspace(roots: [WorkspaceRoot(name: Self.rootName, directory: self.folder)])
    }

    /// The number of notes in the folder.
    internal var noteCount: Int {
        return self.live.workspace.files.count
    }

    /// The notes open for editing.
    internal var openNotes: [URL] {
        return self.live.session.documents.keys.sorted { $0.path < $1.path }
    }

    /// The open notes whose file changed under their unsaved edits.
    internal var conflicts: [URL] {
        return self.openNotes.filter { self.live.conflict(in: $0) != nil }
    }

    /// The open notes that wait for the user: conflicts, and notes whose last save failed.
    internal var unsavedNotes: [URL] {
        return self.openNotes.filter { self.live.conflict(in: $0) != nil || self.saveFailures[$0] != nil }
    }

    /// The open notes whose last save failed, with the system's reason.
    internal private(set) var saveFailures: [URL: String] = [:]

    /// The note's title as the lists show it.
    internal func title(of url: URL) -> String {
        let fileName = url.deletingPathExtension().lastPathComponent
        let file = self.live.fileKey(for: url).flatMap { self.live.workspace.files[$0] }
        return file.map { NoteRecord.title(of: $0.document, source: $0.tree.source, fileName: fileName) } ?? fileName
    }

    /// A note as it is now: with the edits that aren't saved yet while it is open, else from its file. The file is always read, since a change by
    /// another app can still be on its way here. Nil for a note outside the folder, and when there is none that can be read.
    internal func current(_ url: URL) async -> CurrentNote? {
        let url = url.standardizedFileURL
        guard let key = self.live.fileKey(for: url) else {
            return nil
        }
        var known: DiskVersion?
        var file: NoteFileContent?
        repeat {
            known = self.live.diskVersion(of: url)
            file = await NoteFiles.load(url).content
            // A save in between makes what was read an older version of the app's own.
        } while known != self.live.diskVersion(of: url)
        guard let source = self.live.session.documents[url]?.text.string ?? file?.text else {
            return nil
        }
        let isIndexed = self.live.workspace.files[key]?.tree.source.isIdentical(to: source) == true
        let document = isIndexed == true ? self.live.workspace.files[key]?.document : nil
        let theirs = file.flatMap { $0.version == known ? nil : $0.text } ?? self.live.conflict(in: url)?.text
        return CurrentNote(
            url: url, source: source, document: document ?? Normalizer().normalize(org: OrgParser().syntaxTree(source)).document,
            fileSource: theirs.flatMap { $0.isIdentical(to: source) == true ? nil : $0 })
    }

    // MARK: - Lifecycle

    /// Starts watching the folder, indexes every note, then recovers the unsaved edits an earlier session left.
    internal func start() async -> Void {
        let watcher = self.configuration.makeWatcher(self.folder, self.configuration.watcherLatency)
        self.watcher = watcher
        await self.recordsTask.value
        await self.scan()
        await self.recover()
        self.follow(watcher)
    }

    /// Handles the watcher's events. Those that arrived during a scan waited in the stream; repeats are skipped by their version.
    private func follow(_ watcher: FileWatcher) -> Void {
        self.watchTask = Task { [weak self] in
            for await batch in watcher.events {
                await self?.handle(batch)
            }
        }
    }

    /// Whether changes other apps make in the folder arrive by themselves. Without that, only `catchUp()` finds them.
    internal var isWatching: Bool {
        return self.watcher?.isRunning == true
    }

    /// When the folder couldn't be watched, tries again and reads the whole folder, so nothing another app changed is missed. Does nothing
    /// while the folder is watched, or before `start()`.
    internal func catchUp() async -> Void {
        guard let failed = self.watcher, failed.isRunning == false, self.watchTask != nil else {
            return
        }
        failed.stop()
        let watcher = self.configuration.makeWatcher(self.folder, self.configuration.watcherLatency)
        self.watcher = watcher
        self.follow(watcher)
        await self.scan()
    }

    /// Saves every note and closes the library for changes, before it is shut down. Changes that come in while it saves or asks are saved and
    /// asked about too: it closes in the very moment in which each open note is saved, or still has the text whose fate is known and, where
    /// that needs a decision, was agreed to.
    /// - Parameter mayGiveUp: Asks whether these notes, which couldn't be saved, may be given up. Each text is asked about once.
    /// - Returns: False when they may not; the library then goes on as before.
    internal func close(asking mayGiveUp: ([URL: NoteSaveOutcome]) async -> Bool) async -> Bool {
        var decided: [URL: SourceRevision] = [:]
        let isSettled = { (url: URL) in
            return (self.live.isDirty(url) == false && self.live.conflict(in: url) == nil) || decided[url] == self.live.session.documents[url]?.revision
        }
        repeat {
            await self.finishTurns()
            var unsaved: [URL: NoteSaveOutcome] = [:]
            for url in self.openNotes where isSettled(url) == false {
                let revision = self.live.session.documents[url]?.revision
                let outcome = await self.save(url)
                // A note that changed meanwhile has its turn in the next round.
                if outcome != .saved, revision == self.live.session.documents[url]?.revision {
                    unsaved[url] = outcome
                    decided[url] = revision
                }
            }
            unsaved = unsaved.filter(\.value.needsDecision)
            if unsaved.isEmpty == false, await mayGiveUp(unsaved) == false {
                return false
            }
        } while self.turns.isEmpty == false || self.openNotes.allSatisfy(isSettled) == false
        self.isClosed = true
        return true
    }

    /// Waits until no file is being read or changed anymore.
    private func finishTurns() async -> Void {
        while let url = self.turns.keys.first {
            await self.inTurn(for: url) {}
        }
    }

    /// Stops watching the folder and saves every note with unsaved edits. What can't be saved is only kept as a recovery record; `close(asking:)`
    /// asks about that before. Afterwards nothing is written anymore.
    internal func shutDown() async -> Void {
        self.watcher?.stop()
        self.watcher = nil
        await self.watchTask?.value
        self.watchTask = nil
        await self.saveAll()
        await self.finishTurns()
        await self.recovery.finish()
    }

    // MARK: - Disk

    /// Whether the last scan couldn't tell if the note is still there.
    internal func isUnread(_ url: URL) -> Bool {
        return self.lastScan.isUnread(url)
    }

    /// Runs `work` once every earlier read or change of the note's file is done, so none starts from a state another one is about to
    /// replace. `work` must not wait for another turn of the same note.
    private func inTurn<Result>(for url: URL, _ work: () async throws -> Result) async rethrows -> Result {
        self.turnCount += 1
        self.lastTurns[url] = self.turnCount
        if self.turns[url] == nil {
            self.turns[url] = []
        }
        else {
            await withCheckedContinuation { self.turns[url]?.append($0) }
        }
        defer {
            // A scan that started before this turn ended may have seen the file as it was before.
            self.turnCount += 1
            self.lastTurns[url] = self.turnCount
            // The next in line takes the turn over without anyone getting in between.
            if self.turns[url]?.isEmpty == false {
                self.turns[url]?.removeFirst().resume()
            }
            else {
                self.turns[url] = nil
            }
        }
        return try await work()
    }

    /// Reads every note and reports it; notes that are gone leave the index. Notes that can't be read stay. A note the app read or
    /// wrote meanwhile is read again in its turn, since the scan may have seen its file before that.
    internal func scan() async -> Void {
        let start = self.turnCount
        let scan = await NoteFiles.readNotes(in: self.folder)
        self.lastScan = NoteFolderScan(unread: scan.unread)
        let outdated = Set(self.turns.keys).union(self.lastTurns.filter { $0.value > start }.keys)
        var found = Set<URL>()
        for content in scan.contents {
            found.insert(content.url.standardizedFileURL)
            if outdated.contains(content.url) == false {
                self.report(content)
            }
        }
        for key in self.live.workspace.files.keys {
            if let url = self.live.url(for: key), found.contains(url) == false, scan.isUnread(url) == false, outdated.contains(url) == false {
                self.reportRemoval(of: url)
            }
        }
        for url in outdated {
            await self.refresh(url)
        }
    }

    internal func handle(_ batch: [FileWatcher.Event]) async -> Void {
        if batch.contains(where: \.needsRescan) == true {
            await self.scan()
            return
        }
        for url in Set(batch.map { NoteFiles.normalized($0.url) }) where NoteFiles.isNote(url, in: self.folder) == true {
            await self.refresh(url)
        }
    }

    /// Reads one note and reports what became of it.
    internal func refresh(_ url: URL) async -> Void {
        await self.inTurn(for: url) {
            switch await NoteFiles.load(url) {
                case .content(let content):
                    self.report(content)
                case .missing:
                    self.reportRemoval(of: url)
                case .unreadable:
                    // The note stays as it was read last; a later event brings the file back.
                    break
            }
        }
    }

    private func report(_ content: NoteFileContent) -> Void {
        let isKnown = self.live.diskVersion(of: content.url) == content.version
        let hadConflict = self.live.conflict(in: content.url) != nil
        let isTouched = content.dates != nil && content.dates != self.fileDates[content.url]
        if isTouched == true {
            self.fileDates[content.url] = content.dates
        }
        if isKnown == true, hadConflict == false {
            if isTouched == true {
                self.onEvent(.touched(content.url.standardizedFileURL))
            }
            return
        }
        let change = try? self.live.fileChanged(at: content.url, text: content.text, version: content.version)
        switch change {
            case .indexed?:
                self.onEvent(.indexed(content.url.standardizedFileURL))
            case .reloaded(let changes)?:
                // The workspace indexes the reloaded text first, so listeners read the new document.
                self.live.updateIndex()
                self.onEvent(.reloaded(content.url.standardizedFileURL, changes))
                if hadConflict == true {
                    // The edits had been taken back before, so there is nothing left to choose.
                    self.onEvent(.conflict(content.url.standardizedFileURL))
                }
            case .unchanged?:
                // Another app wrote just the unsaved text. The note is saved then, and a conflict is settled.
                self.live.updateIndex()
                self.forgetRecord(of: content.url)
                self.onEvent(.indexed(content.url.standardizedFileURL))
                self.onEvent(.conflict(content.url.standardizedFileURL))
            case .conflict?:
                if isKnown == true {
                    // The other app took its change back: the file is the one the edits started from again.
                    _ = self.live.resolveConflict(in: content.url, keepingEdits: true)
                }
                self.onEvent(.conflict(content.url.standardizedFileURL))
            case .removed?, .removedWhileOpen?, nil:
                // A change is never a removal, and nil means a file outside the folder.
                break
        }
    }

    private func reportRemoval(of url: URL) -> Void {
        self.fileDates[url] = nil
        let hadConflict = self.live.conflict(in: url) != nil
        if (try? self.live.fileRemoved(at: url)) == .removed {
            self.onEvent(.removed(url.standardizedFileURL))
        }
        if hadConflict == true {
            // Without a file there is nothing left to choose.
            self.onEvent(.conflict(url.standardizedFileURL))
        }
    }

    // MARK: - Creating

    /// The most clash numbers tried for one new note's name.
    internal static let maximumNameAttempts = 100

    /// Creates a new note file with `text` in the folder, named by `fileName` with `-2`, `-3`, … on a clash, and reports it
    /// like a file the watcher found. Never replaces a file.
    /// - Returns: The new note's URL, or nil when it couldn't be written.
    internal func createNote(text: String, fileName: NoteFileName) async -> URL? {
        guard self.isClosed == false else {
            return nil
        }
        for attempt in 1 ... Self.maximumNameAttempts {
            let url = self.folder.appending(path: fileName.name(attempt: attempt), directoryHint: .notDirectory).standardizedFileURL
            let result = await self.inTurn(for: url) {
                let result = await NoteFiles.create(text, at: url)
                if case .created(let version) = result {
                    self.report(NoteFileContent(url: url, text: text, version: version))
                }
                return result
            }
            switch result {
                case .created:
                    return url
                case .exists:
                    continue
                case .failed:
                    return nil
            }
        }
        return nil
    }

    /// Indexes the edits that aren't indexed yet, so headings and IDs are found where they are now.
    internal func indexEdits() -> Void {
        self.live.updateIndex()
    }

    /// Whether a note or a heading of the folder has this ID, with the edits that aren't saved yet.
    internal func isKnownID(_ id: String) -> Bool {
        self.indexEdits()
        return self.live.workspace.index.resolve(.id(id), from: FileKey(root: "", path: "")).target != .unresolved(.notFound)
    }

    /// Throws once the library takes no more changes.
    private func checkOpen() throws(LibraryError) -> Void {
        if self.isClosed == true {
            throw .closed
        }
    }

    // MARK: - Ticking

    /// Ticks the checkbox at `offset` of an open note, with its parents and counters, as one undoable edit, and saves at once.
    /// - Throws: `LibraryError.unknownNote` for a note that isn't open, `WorkspaceError.noCheckbox` when there is none at `offset`, and the
    ///   errors of applying and writing the change.
    internal func toggleCheckbox(in url: URL, at offset: Int) async throws -> Void {
        try self.checkOpen()
        let url = url.standardizedFileURL
        if self.live.pendingIndexUpdates.contains(url) == true {
            self.live.updateIndex()
        }
        guard let key = self.live.fileKey(for: url), self.live.session.documents[url] != nil else {
            throw LibraryError.unknownNote(url)
        }
        let edit = try self.live.workspace.toggleCheckbox(in: key, at: offset)
        _ = try self.live.apply(try self.live.changeSet(for: [edit]).transactions)
        _ = self.insertID(into: url)
        self.onEvent(.edited(url))
        try await self.save(url).check(url)
    }

    // MARK: - Title, contexts, tags, and Internote's own keywords

    /// Gives an open note this title. Returns the changes of the source; none when it has the title.
    internal func setTitle(_ title: String, in url: URL) -> [DocumentChange] {
        return self.editHeader(of: url) { NoteTitle.setting(title, in: $0) }
    }

    /// Adds a context or a tag to an open note's file tags, or takes it out. Returns the changes of the source.
    internal func setMention(_ mention: Mention, isOn: Bool, in url: URL) -> [DocumentChange] {
        return self.editHeader(of: url) { isOn == true ? NoteFileTags.adding(mention, to: $0) : NoteFileTags.removing(mention, from: $0) }
    }

    /// Changes an open note's header with the edits for its source, after its ID was inserted. Returns the changes of the source.
    internal func editHeader(of url: URL, _ edits: (String) -> [TextReplacement]) -> [DocumentChange] {
        let url = url.standardizedFileURL
        guard self.isClosed == false, let source = self.live.session.documents[url]?.text.string, edits(source).isEmpty == false else {
            return []
        }
        var changes = self.insertID(into: url)
        if let document = self.live.session.documents[url],
            let edited = try? self.live.apply([Transaction(document: url, expectedRevision: document.revision, replacements: edits(document.text.string))])
        {
            changes += edited
        }
        self.didEdit(url)
        return changes.filter { $0.document == url }
    }

    // MARK: - Trash and sharing

    /// Puts the note into the Trash, a context of its own, or takes it out again, and saves at once.
    internal func setTrashed(_ isTrashed: Bool, in url: URL) async throws -> Void {
        try await self.change(url) { source in
            return isTrashed == true ? NoteFileTags.adding(NoteTrash.mention, to: source) : NoteFileTags.removing(NoteTrash.mention, from: source)
        }
    }

    /// Gives a note this sharing, or takes its own away for nil, and saves at once.
    internal func setSharing(_ sharing: NoteSharing?, in url: URL) async throws -> Void {
        try await self.change(url) { NoteSharing.setting(sharing, in: $0) }
    }

    /// Gives a heading of a note an ID, if it has none, saves at once, and returns the ID.
    /// - Throws: What `headingID(_:in:)` throws, before anything was changed, and what changing a closed note throws.
    internal func makeID(for heading: NoteHeading, in url: URL) async throws -> String {
        var id = ""
        try await self.change(url) { _ in
            let found = try self.headingID(heading, in: url.standardizedFileURL)
            id = found.id
            return found.edits
        }
        return id
    }

    /// Changes a note that may be closed. As for ticking, an open note gets one undoable edit, and a closed one is written
    /// only while it is at the version that was read.
    /// - Throws: `LibraryError.unknownNote` for a note the library doesn't have, `LibraryError.unreadable` for one it can't read,
    ///   and the errors of applying or writing the change.
    private func change(_ url: URL, _ edits: (String) throws -> [TextReplacement]) async throws -> Void {
        try self.checkOpen()
        let url = url.standardizedFileURL
        guard let key = self.live.fileKey(for: url) else {
            throw LibraryError.unknownNote(url)
        }
        try await self.inTurn(for: url) {
            if let document = self.live.session.documents[url] {
                self.indexEdits()
                let replacements = try edits(document.text.string)
                if replacements.isEmpty == false {
                    _ = try self.live.apply([Transaction(document: url, expectedRevision: document.revision, replacements: replacements)])
                    _ = self.insertID(into: url)
                    self.onEvent(.edited(url))
                }
                try await self.saveInTurn(url).check(url)
            }
            else {
                // The index follows the file first, since the place of the ID comes from it.
                let content = try await self.content(of: url)
                self.report(content)
                let replacements = try edits(content.text)
                if replacements.isEmpty == false {
                    // The first change brings the note's ID.
                    let id = self.live.workspace.files[key]?.idInsertion.map { [TextReplacement($0)] } ?? []
                    try await self.write(id + replacements, over: content)
                }
            }
        }
    }

    /// Moves the file of a note in the Trash to the system's Trash, only while it is still at `version`, the one the user saw, and says itself that it is
    /// deleted: another app may have changed the note since, or put another one in its place, also a deleted one. Close the note's tab before.
    /// - Throws: `LibraryError.noteChanged` for another version, and for a note that isn't deleted or has unsaved edits, `LibraryError.writeFailed` when the
    ///   system refuses, and the errors of reading the file.
    internal func recycle(_ url: URL, at version: DiskVersion, with recycler: any Recycling) async throws -> Void {
        try self.checkOpen()
        let url = url.standardizedFileURL
        try await self.inTurn(for: url) {
            let content = try await self.content(of: url)
            guard content.version == version, self.live.session.documents[url] == nil, NoteFileTags.mentions(in: content.text).contains(where: NoteTrash.mention.isSame) == true else {
                self.report(content)
                throw LibraryError.noteChanged(url)
            }
            do {
                _ = try await recycler.recycle([url])
            }
            catch {
                throw LibraryError.writeFailed(error.localizedDescription)
            }
            self.reportRemoval(of: url)
        }
    }

    /// The note's file, or why there is none.
    private func content(of url: URL) async throws -> NoteFileContent {
        guard self.live.fileKey(for: url) != nil else {
            // Not in the notes folder, so it is none of the library's business.
            throw LibraryError.unknownNote(url)
        }
        switch await NoteFiles.load(url) {
            case .content(let content):
                return content
            case .missing:
                throw LibraryError.unknownNote(url)
            case .unreadable(let reason):
                throw LibraryError.unreadable(reason)
        }
    }

    /// Changes a closed note's file, only while it is still at the version that was just read.
    private func write(_ replacements: [TextReplacement], over content: NoteFileContent) async throws -> Void {
        let text = try TextSnapshot(content.text).replacing(replacements).string
        let result = await self.write(text, to: content.url, expecting: content.version)
        guard case .saved(let version) = result else {
            throw self.refused(result, for: content.url)
        }
        self.report(NoteFileContent(url: content.url, text: text, version: version))
    }

    /// Writes a note's file, and says so when a version of another app lost its place meanwhile.
    private func write(_ text: String, to url: URL, expecting version: DiskVersion?) async -> NoteWriteResult {
        let result = await NoteFiles.write(text, to: url, expecting: version, keepingIn: self.recovery.displacedDirectory, moves: self.configuration.moves)
        guard case .interrupted(let rest, let copy) = result else {
            return result
        }
        self.onEvent(.displaced(url, title: self.title(of: url), copy: copy))
        return rest
    }

    /// Reports what a refused write found on disk, and returns why it was refused.
    private func refused(_ result: NoteWriteResult, for url: URL) -> LibraryError {
        switch result {
            case .failed(let reason):
                return .writeFailed(reason)
            case .changed(let content):
                self.report(content)
            default:
                self.reportRemoval(of: url)
        }
        return .noteChanged(url)
    }

    // MARK: - Editing

    /// Opens a view on the note for editing, reading it from disk first when it isn't open yet.
    /// - Throws: `LibraryError.unknownNote` without a file, and `LibraryError.unreadable` for one that can't be read.
    internal func openView(on url: URL) async throws -> ViewID {
        let url = url.standardizedFileURL
        await self.recordsTask.value
        return try await self.inTurn(for: url) {
            if self.live.session.documents[url] == nil {
                try self.open(url, from: try await self.content(of: url))
            }
            return try self.live.openView(on: url)
        }
    }

    /// Opens the note in the workspace with the unsaved text an earlier session left. That text goes on as unsaved edits when the
    /// file is missing or still the one they started from. Over any other file it becomes a conflict, so the file stays as it is.
    /// `content` is the file; nil when there is none.
    private func open(_ url: URL, from content: NoteFileContent?) throws -> Void {
        let record = self.unsettled.removeValue(forKey: url)
        guard let content = content else {
            if let record = record {
                try self.live.open(url, text: record.text, version: nil)
            }
            return
        }
        // Once the note is open its version is known, and nobody would tell the index about it anymore.
        self.report(content)
        if let record = record, record.text.isIdentical(to: content.text) == false, record.startsFrom(content.text) == false {
            try self.live.open(url, text: record.text, version: nil)
            self.report(content)
            return
        }
        try self.live.open(url, text: content.text, version: content.version)
        if let record = record, let document = self.live.session.documents[url] {
            let replacement = TextReplacement(range: 0 ..< content.text.utf8.count, text: record.text)
            _ = try self.live.apply([Transaction(document: url, expectedRevision: document.revision, replacements: [replacement])])
            self.didEdit(url)
        }
    }

    /// Closes the view. When it was the note's last view, the note is saved and closed; a note that could not be saved stays open
    /// with its recovery record.
    @discardableResult
    internal func closeView(_ view: ViewID) async -> NoteSaveOutcome {
        guard let url = self.live.session.views[view]?.document else {
            return .saved
        }
        self.live.closeView(view)
        return await self.save(url)
    }

    /// Runs an editor command. Before the first command that changes the text of a note without an ID, the note gets its
    /// `:ID:`; selection and movement don't count, so a selection computed from the text before the ID still lands right.
    internal func perform(_ command: EditCommand, in view: ViewID) throws(EditError) -> [DocumentChange] {
        guard let url = self.live.session.views[view]?.document else {
            throw EditError.unknownView(view)
        }
        guard self.isClosed == false else {
            return []
        }
        let changes = (Self.changesText(command) == true ? self.insertID(into: url) : []) + (try self.live.perform(command, in: view))
        self.didEdit(url)
        return changes
    }

    /// Replaces a range of an open note's source with `text`, as the editor's text view changed it. With the first change a note
    /// without an ID gets its `:ID:`, after the replacement, whose range is in the text without it. A range the text doesn't have
    /// changes nothing.
    /// - Returns: The changes: the replacement's, then the ID's.
    internal func replace(_ range: Range<Int>, with text: String, in url: URL) -> [DocumentChange] {
        let url = url.standardizedFileURL
        let replacement = TextReplacement(range: range, text: text)
        guard self.isClosed == false, let document = self.live.session.documents[url],
            let changes = try? self.live.apply([Transaction(document: url, expectedRevision: document.revision, replacements: [replacement])])
        else {
            return []
        }
        self.didEdit(url)
        return changes + self.insertID(into: url)
    }

    /// Settles a conflict between unsaved edits and the file on disk. Keeping the edits saves them over the file right away; taking the
    /// file gives them up.
    internal func resolveConflict(in url: URL, keepingEdits: Bool) async -> [DocumentChange] {
        guard self.isClosed == false else {
            return []
        }
        let url = url.standardizedFileURL
        return await self.inTurn(for: url) {
            let changes = keepingEdits == true ? self.live.resolveConflict(in: url, keepingEdits: true) : self.takeFile(url)
            _ = await self.saveInTurn(url)
            return changes
        }
    }

    /// Settles a conflict with the file's text, which the note shows then, like after any reload.
    private func takeFile(_ url: URL) -> [DocumentChange] {
        let changes = self.live.resolveConflict(in: url, keepingEdits: false)
        self.live.updateIndex()
        self.onEvent(.reloaded(url, changes))
        self.onEvent(.conflict(url))
        return changes
    }

    /// Whether a command can change the note's text.
    private static func changesText(_ command: EditCommand) -> Bool {
        switch command {
            case .select, .selectAll, .move, .endUndoGroup, .commitComposition, .cancelComposition:
                return false
            default:
                return true
        }
    }

    private func insertID(into url: URL) -> [DocumentChange] {
        guard let key = self.live.fileKey(for: url), self.live.workspace.files[key]?.idInsertion != nil else {
            return []
        }
        // The insertion belongs to the indexed text, so index first. The latest edits may have brought an ID.
        self.live.updateIndex()
        var changes: [DocumentChange] = []
        if let insertion = self.live.workspace.files[key]?.idInsertion, let changeSet = try? self.live.changeSet(for: [FileEdit(file: key, edit: insertion)]),
            let applied = try? self.live.apply(changeSet.transactions)
        {
            changes = applied
        }
        // Indexing the new text clears the pending insertion, so it is applied only once.
        self.live.updateIndex()
        return changes
    }

    private func didEdit(_ url: URL) -> Void {
        self.saveTimers[url]?.cancel()
        let saveDelay = self.configuration.saveDelay
        self.saveTimers[url] = Task { [weak self] in
            try? await Task.sleep(for: saveDelay)
            if Task.isCancelled == false {
                await self?.save(url)
            }
        }
        if self.recordTimers[url] == nil {
            let interval = self.configuration.recordInterval
            self.recordTimers[url] = Task { [weak self] in
                try? await Task.sleep(for: interval)
                if Task.isCancelled == false {
                    await self?.writeRecord(of: url)
                }
            }
        }
    }

    /// Keeps the note's unsaved text on disk. Returns false when that failed and the text is only in memory.
    @discardableResult
    private func writeRecord(of url: URL) async -> Bool {
        // A save writes the record itself, and then the one that was planned must not come later.
        self.recordTimers[url]?.cancel()
        self.recordTimers[url] = nil
        guard self.live.isDirty(url) == true, let journal = self.live.recoveryJournal(for: url), let document = self.live.session.documents[url] else {
            return true
        }
        return await withCheckedContinuation { continuation in
            self.recovery.write(RecoveryRecord(journal, text: document.text.string)) { continuation.resume(returning: $0) }
        }
    }

    // MARK: - Saving

    /// Saves every note with unsaved edits. Returns the outcome of each note that isn't saved.
    @discardableResult
    internal func saveAll() async -> [URL: NoteSaveOutcome] {
        var unsaved: [URL: NoteSaveOutcome] = [:]
        for url in self.openNotes {
            let outcome = await self.save(url)
            unsaved[url] = outcome == .saved ? nil : outcome
        }
        return unsaved
    }

    /// Writes the note when it has unsaved edits, only while the file is still at the version the edits started from; otherwise
    /// the file's text is reported and becomes a conflict. Afterwards a clean note loses its recovery record, and a note without
    /// views is closed.
    @discardableResult
    internal func save(_ url: URL) async -> NoteSaveOutcome {
        return await self.inTurn(for: url) {
            return await self.saveInTurn(url)
        }
    }

    /// Saves the note in a turn that was already taken.
    private func saveInTurn(_ url: URL) async -> NoteSaveOutcome {
        self.saveTimers[url]?.cancel()
        self.saveTimers[url] = nil
        if self.live.isDirty(url) == false, self.live.conflict(in: url) != nil {
            // The edits were taken back, so there is nothing to choose between anymore: the file is the note.
            _ = self.takeFile(url)
        }
        var reason: String?
        if case .failed(let message) = await self.write(url) {
            reason = message
        }
        if reason != nil || self.saveFailures[url] != nil {
            self.saveFailures[url] = reason
            self.onEvent(.saveFailed(url))
        }
        let unsaved: NoteSaveOutcome.Unsaved = await self.finishSave(url) == true ? .kept : .atRisk
        if let reason = reason {
            return .failed(reason, unsaved)
        }
        return self.live.conflict(in: url) == nil ? .saved : .conflict(unsaved)
    }

    /// Writes the note's unsaved text, if it has any. Returns why nothing was written, if so. A file that was removed is written again,
    /// with its folder.
    private func write(_ url: URL) async -> NoteWriteResult? {
        guard self.live.isDirty(url) == true, let request = self.live.saveRequest(for: url) else {
            if self.unannounced.remove(url) != nil {
                self.live.updateIndex()
                self.onEvent(.indexed(url))
            }
            return nil
        }
        if request.expectedVersion == nil {
            await NoteFiles.restoreFolder(of: url, in: self.folder)
        }
        let result = await self.write(request.text.string, to: request.document, expecting: request.expectedVersion)
        guard case .saved(let version) = result else {
            _ = self.refused(result, for: request.document)
            if case .changed(let content) = result, content.version == request.expectedVersion {
                // The other app took its change back meanwhile, so the edits fit the file again.
                return await self.write(url)
            }
            // Not twice: without an expected version, a missing file is no reason to refuse.
            return result == .removed ? await self.write(url) : result
        }
        self.live.didSave(request, version: version)
        // The saved text becomes what the workspace and the note index describe.
        self.live.updateIndex()
        if self.live.isDirty(url) == true {
            // The note index skips a note with newer edits. Should those be taken back, no other save would tell it about this one.
            self.unannounced.insert(url)
        }
        else {
            self.unannounced.remove(url)
        }
        self.onEvent(.indexed(request.document))
        return nil
    }

    /// Forgets the recovery record of a saved note and closes it when it has no views, or keeps the unsaved text. Returns false when
    /// that text is only in memory.
    private func finishSave(_ url: URL) async -> Bool {
        guard self.live.session.documents[url] != nil, self.live.isDirty(url) == false else {
            return await self.writeRecord(of: url)
        }
        self.forgetRecord(of: url)
        if self.live.session.views.values.contains(where: { $0.document == url }) == false {
            self.live.close(url)
        }
        return true
    }

    private func forgetRecord(of url: URL) -> Void {
        self.recordTimers[url]?.cancel()
        self.recordTimers[url] = nil
        self.recovery.remove(for: url)
    }

    // MARK: - Recovery

    /// Saves the unsaved texts an earlier session left. A note whose file changed meanwhile stays open as a conflict; see `conflicts`.
    /// The text of a file that can't be read now waits until the note is opened, or for the next start.
    private func recover() async -> Void {
        for url in self.unsettled.keys {
            await self.inTurn(for: url) {
                let state = await NoteFiles.load(url)
                if case .unreadable = state {
                    return
                }
                try? self.open(url, from: state.content)
                if self.live.conflict(in: url) == nil {
                    _ = await self.saveInTurn(url)
                }
            }
        }
    }
}
