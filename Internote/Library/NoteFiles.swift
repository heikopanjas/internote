import CryptoKit
import Foundation
import IntertextHost

/// Reads and writes note files. Every function is nonisolated and async ones run off the main actor, so disk access never blocks
/// the interface.
internal enum NoteFiles {
    /// What some editors on Windows put at the start of a UTF-8 file.
    internal static let byteOrderMark = Data([0xEF, 0xBB, 0xBF])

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

    /// The version of a file with this content: its SHA-256 digest. Unlike time stamps it changes exactly when the content does, and
    /// the version of a text is known before it is written.
    internal static func version(of content: Data) -> DiskVersion {
        return DiskVersion(SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined())
    }

    /// The file's creation and modification dates; nil when there is no regular file.
    @concurrent
    internal static func dates(of url: URL) async -> NoteFileDates? {
        var info = stat()
        guard stat(url.path(percentEncoded: false), &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            return nil
        }
        return Self.dates(info)
    }

    private static func dates(_ info: stat) -> NoteFileDates {
        return NoteFileDates(created: Self.date(info.st_birthtimespec), modified: Self.date(info.st_mtimespec))
    }

    private static func date(_ time: timespec) -> Date {
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }

    /// The note's text and version, or why there is none. A folder named like a note is no note.
    internal static func read(_ url: URL) -> NoteFileState {
        var info = stat()
        if stat(url.path(percentEncoded: false), &info) != 0 {
            let code = errno
            return code == ENOENT || code == ENOTDIR ? .missing : .unreadable(Self.message(code))
        }
        guard info.st_mode & S_IFMT == S_IFREG else {
            return .missing
        }
        do {
            let data = try Data(contentsOf: url)
            let isMarked = data.starts(with: Self.byteOrderMark)
            guard let text = String(data: isMarked == true ? data.dropFirst(Self.byteOrderMark.count) : data, encoding: .utf8) else {
                return .unreadable(String(localized: "The file isn't UTF-8 text."))
            }
            return .content(NoteFileContent(url: url, text: text, version: Self.version(of: data), dates: Self.dates(info), isMarked: isMarked))
        }
        catch {
            return .unreadable(error.localizedDescription)
        }
    }

    internal static func message(_ code: Int32) -> String {
        return String(cString: strerror(code)) + "."
    }

    /// What went wrong while a file was written, without the name Foundation puts into its messages: it is the hidden one of a file the
    /// user knows nothing about.
    internal static func reason(_ error: any Error) -> String {
        let cause = (error as NSError).underlyingErrors.lazy.map { $0 as NSError }.first { $0.domain == NSPOSIXErrorDomain }
        return cause.map { Self.message(Int32($0.code)) } ?? error.localizedDescription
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

    // MARK: - Writing

    /// A hidden name in the same folder, for a file that is renamed once it is complete.
    internal static func temporary(for url: URL) -> URL {
        return url.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).internote-tmp", directoryHint: .notDirectory)
    }

    /// Deletes one of these hidden files.
    internal static func remove(_ temporary: URL) -> Void {
        unlink(temporary.path(percentEncoded: false))
    }

    /// Creates a new file with `text`, never replacing an existing one: the text goes to a hidden file in the same folder,
    /// which then takes the name while it is free, so the note appears complete or not at all.
    @concurrent
    internal static func create(_ text: String, at url: URL) async -> NoteCreateResult {
        let temporary = Self.temporary(for: url)
        // Once the note has its name the temporary one is gone, so this only cleans up after a failure.
        defer { Self.remove(temporary) }
        let data = Data(text.utf8)
        do {
            try data.write(to: temporary)
        }
        catch {
            return .failed(Self.reason(error))
        }
        let code = FileMoves.live.place(temporary, url)
        guard code == 0 else {
            return code == EEXIST ? .exists : .failed(Self.message(code))
        }
        return .created(Self.version(of: data))
    }

    /// Writes `text`, but only while the file is still at `expectedVersion`; nil expects no file. A version of another app that comes in
    /// between and loses its place is kept in `directory`.
    @concurrent
    internal static func write(_ text: String, to url: URL, expecting expectedVersion: DiskVersion?, keepingIn directory: URL, moves: FileMoves = .live) async -> NoteWriteResult {
        if let expectedVersion = expectedVersion {
            return Self.replace(url, with: text, expecting: expectedVersion, keepingIn: directory, moves: moves)
        }
        switch await Self.create(text, at: url) {
            case .created(let version):
                return .saved(version)
            case .exists:
                let refusal = Self.refusal(at: url)
                // A folder, or a link whose file is gone. Reporting that as removed would only make the caller try the same again.
                return refusal == .removed ? .failed(String(localized: "Something else is in the place of its file.")) : refusal
            case .failed(let reason):
                return .failed(reason)
        }
    }

    /// Makes the folder of a note again that was deleted with it. Not the notes folder `root` itself: without that, its volume may
    /// just not be there, and a folder of the same name would take its place.
    @concurrent
    internal static func restoreFolder(of url: URL, in root: URL) async -> Void {
        if FileManager.default.fileExists(atPath: root.path(percentEncoded: false)) == true {
            // A failure shows when the note is written.
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
    }
}
