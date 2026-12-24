import Foundation
import IntertextHost

@testable import Internote

/// A temporary notes folder with helpers to write and read note files.
final class NoteFolder {
    let temporary: TemporaryFolder

    init() throws {
        self.temporary = try TemporaryFolder()
    }

    /// The folder's real path, as FSEvents and the library report it.
    var url: URL {
        return NoteFiles.canonical(self.temporary.url)
    }

    func url(_ path: String) -> URL {
        return self.url.appending(path: path, directoryHint: .notDirectory).standardizedFileURL
    }

    @discardableResult
    func write(_ path: String, _ text: String) throws -> URL {
        let url = self.url(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    func read(_ path: String) throws -> String {
        return try String(contentsOf: self.url(path), encoding: .utf8)
    }

    /// The version of a note's file now; nil when it can't be read.
    func version(_ path: String) -> DiskVersion? {
        return NoteFiles.read(self.url(path)).content?.version
    }

    /// Sets the permissions of a file or folder; the folder itself for an empty path.
    func setPermissions(_ permissions: Int, of path: String = "") throws {
        let url = path.isEmpty == true ? self.url : self.url(path)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path(percentEncoded: false))
    }

    func remove(_ path: String) throws {
        try FileManager.default.removeItem(at: self.url(path))
    }
}
