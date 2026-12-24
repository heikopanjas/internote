import CryptoKit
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
            guard let text = String(data: data, encoding: .utf8) else {
                return .unreadable(String(localized: "The file isn't UTF-8 text."))
            }
            return .content(NoteFileContent(url: url, text: text, version: Self.version(of: data)))
        }
        catch {
            return .unreadable(error.localizedDescription)
        }
    }

    private static func message(_ code: Int32) -> String {
        return String(cString: strerror(code))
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
    private static func temporary(for url: URL) -> URL {
        return url.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).internote-tmp", directoryHint: .notDirectory)
    }

    /// Creates a new file with `text`, never replacing an existing one: the text goes to a hidden file in the same folder,
    /// which is then renamed with `RENAME_EXCL`, so the note appears complete or not at all.
    @concurrent
    internal static func create(_ text: String, at url: URL) async -> NoteCreateResult {
        let temporary = Self.temporary(for: url)
        // After a successful rename the temporary name is gone, so this only cleans up after a failure.
        defer { unlink(temporary.path(percentEncoded: false)) }
        let data = Data(text.utf8)
        do {
            try data.write(to: temporary)
        }
        catch {
            return .failed(error.localizedDescription)
        }
        if renamex_np(temporary.path(percentEncoded: false), url.path(percentEncoded: false), UInt32(RENAME_EXCL)) != 0 {
            let code = errno
            return code == EEXIST ? .exists : .failed(Self.message(code))
        }
        return .created(Self.version(of: data))
    }

    /// Writes `text`, but only while the file is still at `expectedVersion`; nil expects no file.
    @concurrent
    internal static func write(_ text: String, to url: URL, expecting expectedVersion: DiskVersion?) async -> NoteWriteResult {
        if let expectedVersion = expectedVersion {
            return Self.replace(url, with: text, expecting: expectedVersion, exchange: Self.exchange)
        }
        switch await Self.create(text, at: url) {
            case .created(let version):
                return .saved(version)
            case .exists:
                return Self.refusal(at: url)
            case .failed(let reason):
                return .failed(reason)
        }
    }

    /// Replaces the file at `url` with `text`, complete or not at all, only while it is at `expected`.
    ///
    /// Checking the file and then replacing it would lose what another app writes in between. So the new file and the old one
    /// exchange their names, and what comes out is checked: if it isn't the expected file, it goes back.
    /// `exchange` exchanges the names of two files and returns 0 or the error code; see ``exchange(_:_:)``.
    internal static func replace(_ url: URL, with text: String, expecting expected: DiskVersion, exchange: (URL, URL) -> Int32) -> NoteWriteResult {
        // Renaming a symbolic link would leave the note itself alone.
        let url = url.resolvingSymlinksInPath()
        guard Self.read(url).content?.version == expected else {
            return Self.refusal(at: url)
        }
        let temporary = Self.temporary(for: url)
        let data = Data(text.utf8)
        do {
            try data.write(to: temporary)
            try Self.copyAttributes(of: url, to: temporary)
        }
        catch {
            unlink(temporary.path(percentEncoded: false))
            return .failed(error.localizedDescription)
        }
        let written = Self.version(of: data)
        var code = exchange(temporary, url)
        if code == ENOTSUP || code == EINVAL {
            // The volume can't exchange names. Checking again right before the rename leaves a moment in which another app's change
            // would be lost; there is no way to close it there.
            guard Self.read(url).content?.version == expected else {
                unlink(temporary.path(percentEncoded: false))
                return Self.refusal(at: url)
            }
            code = rename(temporary.path(percentEncoded: false), url.path(percentEncoded: false)) == 0 ? 0 : errno
        }
        else if code == 0, Self.read(temporary).content?.version != expected {
            code = exchange(temporary, url)
            // Should yet another version have been written over the new file meanwhile, that one is the latest and stays.
            if code == 0, Self.read(temporary).content?.version != written {
                code = exchange(temporary, url)
            }
            if code == 0 {
                unlink(temporary.path(percentEncoded: false))
            }
            return code == 0 ? Self.refusal(at: url) : .failed(Self.message(code))
        }
        unlink(temporary.path(percentEncoded: false))
        return code == 0 ? .saved(written) : (code == ENOENT ? .removed : .failed(Self.message(code)))
    }

    /// Exchanges the names of two files in one step. Returns 0 or the error code.
    internal static func exchange(_ first: URL, _ second: URL) -> Int32 {
        return renamex_np(first.path(percentEncoded: false), second.path(percentEncoded: false), UInt32(RENAME_SWAP)) == 0 ? 0 : errno
    }

    /// Why nothing was written: what is at `url` now.
    private static func refusal(at url: URL) -> NoteWriteResult {
        switch Self.read(url) {
            case .content(let content):
                return .changed(content)
            case .missing:
                return .removed
            case .unreadable(let reason):
                return .failed(reason)
        }
    }

    /// Gives `copy` the permissions, creation date, access control list, and extended attributes, such as Finder tags, of `original`.
    private static func copyAttributes(of original: URL, to copy: URL) throws -> Void {
        let path = copy.path(percentEncoded: false)
        _ = copyfile(original.path(percentEncoded: false), path, nil, copyfile_flags_t(COPYFILE_ACL | COPYFILE_XATTR))
        let attributes = try FileManager.default.attributesOfItem(atPath: original.path(percentEncoded: false))
        try FileManager.default.setAttributes(attributes.filter { $0.key == .posixPermissions || $0.key == .creationDate }, ofItemAtPath: path)
    }
}
