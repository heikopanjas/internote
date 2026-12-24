import Foundation
import IntertextHost

/// Reads and writes note files. Every function is nonisolated and async ones run off the main actor, so disk access never blocks
/// the interface.
internal enum NoteFiles {
    /// Whether `url`, a file inside `folder`, is a note: an `.org` file whose path below the folder has no hidden component, so
    /// Emacs lock files (`.#name.org`) and anything in hidden folders such as `.git` are skipped, as are backups (`name.org~`).
    internal static func isNote(_ url: URL, in folder: URL) -> Bool {
        let components = url.pathComponents.dropFirst(folder.pathComponents.count)
        guard url.pathExtension == "org", url.lastPathComponent.hasSuffix("~") == false, components.isEmpty == false else {
            return false
        }
        return components.allSatisfy { $0.hasPrefix(".") == false }
    }

    /// The folder's real path, with symbolic links resolved by `realpath`, then ``normalized(_:)``.
    internal static func canonical(_ folder: URL) -> URL {
        let path = folder.withUnsafeFileSystemRepresentation { representation -> String? in
            guard let representation = representation, let resolved = realpath(representation, nil) else {
                return nil
            }
            defer { free(resolved) }
            return String(cString: resolved)
        }
        return Self.normalized(URL(filePath: path ?? folder.path(percentEncoded: false), directoryHint: .isDirectory))
    }

    /// `url` without the `/private` of `/private/var`, `/private/tmp`, and `/private/etc`. Real paths, as FSEvents and directory
    /// listings report them, carry it, but `URL.standardizedFileURL`, which Intertext applies to every URL, drops it only while the
    /// file exists; a removed note would no longer match its folder. Without the prefix, standardizing never changes the path.
    internal static func normalized(_ url: URL) -> URL {
        let path = url.path(percentEncoded: false)
        for prefix in ["/private/var/", "/private/tmp/", "/private/etc/"] where path.hasPrefix(prefix) == true {
            return URL(filePath: String(path.dropFirst("/private".count)), directoryHint: url.hasDirectoryPath ? .isDirectory : .notDirectory)
        }
        return url
    }

    /// The version of the regular file at `url`: its modification time in nanoseconds and its size, as `"<mtime>-<size>"`. Nil
    /// when there is no regular file.
    internal static func version(of url: URL) -> DiskVersion? {
        var info = stat()
        guard stat(url.path(percentEncoded: false), &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            return nil
        }
        return Self.version(from: info)
    }

    /// The version of a file that was just written. Should it vanish at once, the zero version never matches, and the watcher's
    /// event for the removal corrects it.
    private static func writtenVersion(of url: URL) -> DiskVersion {
        var info = stat()
        _ = stat(url.path(percentEncoded: false), &info)
        return Self.version(from: info)
    }

    private static func version(from info: stat) -> DiskVersion {
        let nanoseconds = Int64(info.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(info.st_mtimespec.tv_nsec)
        return DiskVersion("\(nanoseconds)-\(info.st_size)")
    }

    /// The file's creation and modification dates; nil when there is no regular file.
    @concurrent
    internal static func dates(of url: URL) async -> NoteFileDates? {
        var info = stat()
        guard stat(url.path(percentEncoded: false), &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            return nil
        }
        return NoteFileDates(created: Self.date(info.st_birthtimespec), modified: Self.date(info.st_mtimespec))
    }

    private static func date(_ time: timespec) -> Date {
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }

    /// The note's text and version, or why there is none. The version is taken before reading, so a change during the read leaves an
    /// older version that the next watcher event corrects.
    internal static func read(_ url: URL) -> NoteFileState {
        // A folder named like a note is no error, and no note.
        errno = 0
        guard let version = Self.version(of: url) else {
            return errno == EACCES ? .unreadable(String(cString: strerror(EACCES))) : .missing
        }
        do {
            guard let text = String(data: try Data(contentsOf: url), encoding: .utf8) else {
                return .unreadable(String(localized: "The file isn't UTF-8 text."))
            }
            return .content(NoteFileContent(url: url, text: text, version: version))
        }
        catch {
            return .unreadable(error.localizedDescription)
        }
    }

    /// Reads one note off the main actor, like `read(_:)`.
    @concurrent
    internal static func load(_ url: URL) async -> NoteFileState {
        return Self.read(url)
    }

    /// Reads every note under `folder`, and says which files and folders couldn't be read.
    @concurrent
    internal static func readNotes(in folder: URL) async -> NoteFolderScan {
        var scan = NoteFolderScan()
        var unlisted: [URL] = []
        let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) { url, _ in
            unlisted.append(url)
            return true
        }
        while let listed = enumerator?.nextObject() as? URL {
            let url = Self.normalized(listed)
            if Self.isNote(url, in: folder) == true {
                switch Self.read(url) {
                    case .content(let content):
                        scan.contents.append(content)
                    case .unreadable:
                        scan.unread.append(url)
                    case .missing:
                        // Gone since the folder was listed, or a folder named like a note.
                        break
                }
            }
        }
        scan.unread += unlisted.map(Self.normalized)
        return scan
    }

    /// Reads each file.
    @concurrent
    internal static func read(_ urls: [URL]) async -> [URL: NoteFileState] {
        return Dictionary(uniqueKeysWithValues: urls.map { ($0, Self.read($0)) })
    }

    /// Creates a new file with `text`, never replacing an existing one: the text goes to a hidden file in the same folder,
    /// which is then renamed with `RENAME_EXCL`, so the note appears complete or not at all.
    @concurrent
    internal static func create(_ text: String, at url: URL) async -> NoteCreateResult {
        let temporary = url.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).internote-tmp", directoryHint: .notDirectory)
        do {
            try Data(text.utf8).write(to: temporary)
        }
        catch {
            return .failed(error.localizedDescription)
        }
        let result = renamex_np(temporary.path(percentEncoded: false), url.path(percentEncoded: false), UInt32(RENAME_EXCL))
        let code = errno
        // After a successful rename the temporary name is gone, so this only cleans up after a failure.
        unlink(temporary.path(percentEncoded: false))
        if result != 0 {
            return code == EEXIST ? .exists : .failed(String(cString: strerror(code)))
        }
        return .created(Self.writtenVersion(of: url))
    }

    /// Applies an engine edit to a closed note, only while the file is at the version the edit was computed from.
    @concurrent
    internal static func apply(_ edit: ClosedFileEdit) async -> NoteEditResult {
        let content: NoteFileContent
        switch Self.read(edit.file) {
            case .content(let current):
                content = current
            case .missing:
                return .stale(nil)
            case .unreadable(let reason):
                return .failed(reason)
        }
        guard content.version == edit.expectedVersion, let text = edit.applied(to: content.text) else {
            return .stale(content)
        }
        do {
            try Data(text.utf8).write(to: edit.file, options: .atomic)
        }
        catch {
            return .failed(error.localizedDescription)
        }
        return .applied(NoteFileContent(url: edit.file, text: text, version: Self.writtenVersion(of: edit.file)))
    }

    /// Writes `text` atomically, but only while the file is still at `expectedVersion`; nil expects no file.
    @concurrent
    internal static func write(_ text: String, to url: URL, expecting expectedVersion: DiskVersion?) async -> NoteWriteResult {
        let current = Self.version(of: url)
        if current != expectedVersion {
            switch Self.read(url) {
                case .content(let content):
                    return .changed(content)
                case .missing:
                    return .removed
                case .unreadable(let reason):
                    return .failed(reason)
            }
        }
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
        }
        catch {
            return .failed(error.localizedDescription)
        }
        return .saved(Self.writtenVersion(of: url))
    }
}
