import Foundation
import IntertextCore
import IntertextIndex

/// Finds the notes that links in notes lead to, and the places in them.
@MainActor
internal struct NoteLinks {
    internal nonisolated static let idPrefix = "id:"
    internal nonisolated static let filePrefix = "file:"
    /// What follows it is a place in the file, such as `*Heading`; a single colon belongs to a name.
    private nonisolated static let separator = "::"

    internal let library: NotesLibrary
    /// Nil without an index, in which case no note is found by its ID.
    internal let store: NoteIndexStore?

    /// Where a link in `note` leads. Without a note, as in the capture panel, there is nothing a link within a note could be about.
    internal func target(of destination: String, from note: URL?) async -> NoteLinkTarget {
        let parts = destination.components(separatedBy: Self.separator)
        let part = parts.count > 1 ? parts.dropFirst().joined(separator: Self.separator) : ""
        if destination.hasPrefix(Self.idPrefix) == true {
            if let heading = self.heading(withIDIn: destination) {
                return .note(heading.note, place: heading.place)
            }
            return await self.note(withIDIn: destination).map { self.target(of: part, in: $0) } ?? .missing
        }
        if destination.hasPrefix(Self.filePrefix) == true {
            return self.note(atFile: destination, from: note).map { self.target(of: part, in: $0) } ?? .missing
        }
        if let url = URL(string: destination), url.scheme != nil {
            return .external(url)
        }
        return note.map { self.target(of: destination, in: $0) } ?? .missing
    }

    // MARK: - Notes

    /// The note with the link's ID, or the one with the heading that has it.
    internal func note(withIDIn destination: String) async -> URL? {
        guard let path = try? await self.store?.path(forID: Self.id(in: destination)) else {
            return self.heading(withIDIn: destination)?.note
        }
        return self.library.folder.appending(path: path)
    }

    /// The path starts at `note`, the one the link is in; without one at the notes folder. Only notes the folder has are found.
    internal func note(atFile destination: String, from note: URL?) -> URL? {
        let path = destination.dropFirst(Self.filePrefix.count).components(separatedBy: Self.separator)[0]
        let url = (note?.deletingLastPathComponent() ?? self.library.folder).appending(path: path).standardizedFileURL
        let isNote = self.library.live.fileKey(for: url) != nil && NoteFiles.isNote(url, in: self.library.folder) == true
        return isNote == true && FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) == true ? url : nil
    }

    private static func id(in destination: String) -> String {
        return destination.dropFirst(Self.idPrefix.count).components(separatedBy: Self.separator)[0]
    }

    // MARK: - Places in notes

    /// The heading, or the other part of a note, that has the link's ID itself.
    private func heading(withIDIn destination: String) -> (note: URL, place: Int)? {
        self.library.indexEdits()
        // IDs count in all notes, so it doesn't matter which one the link is in.
        let found = self.library.live.workspace.index.resolve(.id(Self.id(in: destination)), from: FileKey(root: "", path: ""))
        guard let span = found.span, let key = found.target.file, let url = self.library.live.url(for: key) else {
            return nil
        }
        return (url, span.start.utf8Offset)
    }

    private func target(of part: String, in note: URL) -> NoteLinkTarget {
        guard part.isEmpty == false else {
            return .note(note, place: nil)
        }
        return self.place(of: part, in: note).map { .note(note, place: $0) } ?? .partMissing(note, part.trimmingCharacters(in: CharacterSet(charactersIn: "*# ")))
    }

    /// Finds what org does: `*Heading` by its text, `#name` by its `CUSTOM_ID`, and anything else by a `#+NAME:`, a target such as `<<name>>`, or the
    /// text of a heading.
    private func place(of part: String, in note: URL) -> Int? {
        self.library.indexEdits()
        guard let key = self.library.live.fileKey(for: note), let file = self.library.live.workspace.files[key] else {
            return nil
        }
        let headings = file.document.blocks.compactMap { block -> Heading? in
            guard case .heading(let heading) = block else {
                return nil
            }
            return heading
        }
        if part.hasPrefix("#") == true {
            return headings.first { $0.customID == String(part.dropFirst()) }?.span?.start.utf8Offset
        }
        if part.hasPrefix("*") == false {
            if let span = self.library.live.workspace.index.resolve(.anchor(.name(part)), from: key).span {
                return span.start.utf8Offset
            }
            let source = file.tree.source
            if let target = source.range(of: "<<\(part)>>", options: .caseInsensitive) {
                return source.utf8.distance(from: source.startIndex, to: target.lowerBound)
            }
        }
        let words = Self.words(part)
        return headings.first { Self.words($0.title.plainText) == words }?.span?.start.utf8Offset
    }

    /// The words of a heading as org compares them: without counters and priorities, and whatever the case. Emacs writes the markup of a heading into a
    /// link and Intertext leaves it out, so it doesn't count either.
    private static func words(_ heading: String) -> [String] {
        let text = heading.replacing(/\[(?:#\w+|\d*%|\d*\/\d*)\]/, with: " ").filter { "*/_+=~".contains($0) == false }
        return text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
