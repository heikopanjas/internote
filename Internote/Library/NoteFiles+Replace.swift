import Foundation
import IntertextHost

/// Replacing a note's file without ever losing what another app writes at the same time.
///
/// A file whose content nobody has looked at is never written over and never deleted. What can't go back into its place is kept as a copy,
/// and the result names it.
extension NoteFiles {
    /// Replaces the file of `note` with `text`, complete or not at all, only while it is at `expected`.
    ///
    /// Checking the file and then replacing it would lose what another app writes in between. So the new file and the old one
    /// exchange their names, and what comes out is checked: if it isn't the expected file, it goes back. When yet another version comes out
    /// then, nothing moves anymore, since every further exchange can push out a newer one: that version goes into `directory`.
    internal static func replace(_ note: URL, with text: String, expecting expected: DiskVersion, keepingIn directory: URL, moves: FileMoves = .live) -> NoteWriteResult {
        guard let current = Self.read(note).content, current.version == expected else {
            return Self.refusal(at: note)
        }
        // Renaming a symbolic link would leave the file itself alone. What is found there is still reported as the note's.
        let url = note.resolvingSymlinksInPath()
        let temporary = Self.temporary(for: url)
        let data = (current.isMarked == true ? Self.byteOrderMark : Data()) + Data(text.utf8)
        do {
            try data.write(to: temporary)
            let code = moves.copyMetadata(url, temporary)
            guard code == 0 else {
                // The note's own file still has everything, so it stays.
                Self.remove(temporary)
                return Self.failure(code)
            }
            try Self.copyAttributes(of: url, to: temporary)
        }
        catch {
            Self.remove(temporary)
            return .failed(Self.reason(error))
        }
        let written = Self.version(of: data)
        let code = moves.exchange(temporary, url)
        if code == ENOTSUP || code == EINVAL {
            defer { Self.remove(temporary) }
            return Self.replaceInSteps(note, at: url, with: temporary, version: written, expecting: expected, keepingIn: directory, moves: moves)
        }
        guard code == 0 else {
            Self.remove(temporary)
            return Self.failure(code)
        }
        // What was in the note's place has the temporary name now, so from here on it is only deleted when it is known.
        if Self.version(at: temporary) == expected {
            Self.remove(temporary)
            return .saved(written)
        }
        if moves.exchange(temporary, url) == 0, Self.version(at: temporary) == written {
            Self.remove(temporary)
            return Self.refusal(at: note)
        }
        return Self.interrupted(note, by: temporary, keepingIn: directory)
    }

    /// Replaces the file on a volume that can't exchange names. The old file steps aside first and is checked there, where no other app writes,
    /// and the new one takes only a free place. `temporary` is always the app's own. For that moment the note has no file; should the app or the volume go away just then, both
    /// files are still in the folder, and the recovery record has the text.
    private static func replaceInSteps(
        _ note: URL, at url: URL, with temporary: URL, version: DiskVersion, expecting expected: DiskVersion, keepingIn directory: URL, moves: FileMoves
    ) -> NoteWriteResult {
        let aside = Self.temporary(for: url)
        let stepped = FileMoves.rename(url, aside)
        guard stepped == 0 else {
            return Self.failure(stepped)
        }
        var refused: Int32 = 0
        if Self.version(at: aside) == expected {
            refused = moves.place(temporary, url)
            if refused == 0 || refused == EEXIST {
                // The note has the new text, or a newer one of another app: the old one is no longer needed either way.
                Self.remove(aside)
                return refused == 0 ? .saved(version) : Self.refusal(at: note)
            }
        }
        guard moves.place(aside, url) == 0 else {
            return Self.interrupted(note, by: aside, keepingIn: directory)
        }
        return refused == 0 ? Self.refusal(at: note) : Self.failure(refused)
    }

    /// Keeps a version that has no place anymore in `directory`, under a name of its own. Where that fails, it stays where it is.
    private static func interrupted(_ note: URL, by file: URL, keepingIn directory: URL) -> NoteWriteResult {
        let name = "\(note.deletingPathExtension().lastPathComponent)-\(UUID().uuidString.prefix(8)).org"
        let copy = directory.appending(path: name, directoryHint: .notDirectory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: file, to: copy)
            return .interrupted(Self.refusal(at: note), kept: copy)
        }
        catch {
            return .interrupted(Self.refusal(at: note), kept: file)
        }
    }

    /// The version of the file's content, text or not; nil when it can't be read.
    private static func version(at url: URL) -> DiskVersion? {
        return (try? Data(contentsOf: url)).map(Self.version(of:))
    }

    private static func failure(_ code: Int32) -> NoteWriteResult {
        return code == ENOENT ? .removed : .failed(Self.message(code))
    }

    /// Why nothing was written: what is at `url` now.
    internal static func refusal(at url: URL) -> NoteWriteResult {
        switch Self.read(url) {
            case .content(let content):
                return .changed(content)
            case .missing:
                return .removed
            case .unreadable(let reason):
                return .failed(reason)
        }
    }

    /// Gives `copy` the permissions and creation date of `original`. This comes last: nothing else could be written to a file that is read-only.
    private static func copyAttributes(of original: URL, to copy: URL) throws -> Void {
        let attributes = try FileManager.default.attributesOfItem(atPath: original.path(percentEncoded: false))
        try FileManager.default.setAttributes(attributes.filter { $0.key == .posixPermissions || $0.key == .creationDate }, ofItemAtPath: copy.path(percentEncoded: false))
    }
}
