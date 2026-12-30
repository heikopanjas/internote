import Foundation
import IntertextCore
import IntertextIndex
import IntertextOrg

/// Finds the notes that links in notes lead to, and the places in them.
///
/// IDs are looked up only here, in Intertext's index of all notes, which has the edits that aren't saved yet. Several notes or headings can claim the same
/// ID; then a link with it leads nowhere, since any choice could be the wrong one.
@MainActor
internal struct NoteLinks {
    internal nonisolated static let idPrefix = "id:"
    internal nonisolated static let filePrefix = "file:"
    /// What follows it is a place in the file, such as `*Heading`; a single colon belongs to a name.
    private nonisolated static let separator = "::"

    /// Who has an ID.
    private enum Claim {
        case none
        case several
        /// A note, or a heading or another part of it, at a place in its source.
        case one(URL, place: Int?)
    }

    internal let library: NotesLibrary

    /// Where a link in `note` leads, after its file was read again, which another app may have changed or replaced just now.
    internal func currentTarget(of destination: String, from note: URL?) async -> NoteLinkTarget {
        switch self.target(of: destination, from: note) {
            case .note(let url, _), .partMissing(let url, _):
                await self.library.refresh(url)
                return self.target(of: destination, from: note)
            case let other:
                return other
        }
    }

    /// Where a link in `note` leads, as it is written there. Without a note, as in the capture panel, there is nothing a link within a note could be about.
    internal func target(of destination: String, from note: URL?) -> NoteLinkTarget {
        let destination = OrgLinkEscape.unescaped(destination)
        if destination.hasPrefix(Self.idPrefix) == true {
            return self.target(ofID: String(destination.dropFirst(Self.idPrefix.count)))
        }
        if destination.hasPrefix(Self.filePrefix) == true {
            let parts = destination.dropFirst(Self.filePrefix.count).components(separatedBy: Self.separator)
            return self.note(atPath: parts[0], from: note).map { self.target(of: parts.dropFirst().joined(separator: Self.separator), in: $0) } ?? .missing
        }
        if let url = URL(string: destination), url.scheme != nil {
            return .external(url)
        }
        return note.map { self.target(of: destination, in: $0) } ?? .missing
    }

    // MARK: - Notes

    /// The path starts at `note`, the one the link is in; without one at the notes folder. Only notes the folder has are found.
    private func note(atPath path: String, from note: URL?) -> URL? {
        let url = (note?.deletingLastPathComponent() ?? self.library.folder).appending(path: path).standardizedFileURL
        let isNote = self.library.live.fileKey(for: url) != nil && NoteFiles.isNote(url, in: self.library.folder) == true
        return isNote == true && FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) == true ? url : nil
    }

    // MARK: - IDs

    /// An ID may have two colons in it, so the longest one that somebody has counts, and what follows it is a part of the note, such as `*Heading`.
    private func target(ofID text: String) -> NoteLinkTarget {
        self.library.indexEdits()
        let pieces = text.components(separatedBy: Self.separator)
        for count in (1 ... pieces.count).reversed() {
            switch self.claim(of: pieces.prefix(count).joined(separator: Self.separator)) {
                case .none:
                    continue
                case .several:
                    return .ambiguous
                case .one(let url, place: nil):
                    return self.target(of: pieces.dropFirst(count).joined(separator: Self.separator), in: url)
                case .one(let url, let place):
                    return .note(url, place: place)
            }
        }
        return .missing
    }

    /// Emacs tells IDs apart by their case. Here one that only differs in it is still found, unless there are several.
    private func claim(of id: String) -> Claim {
        let exact = self.exactClaim(of: id)
        guard case .none = exact else {
            return exact
        }
        let similar = self.library.live.workspace.index.ids.filter { $0.caseInsensitiveCompare(id) == .orderedSame }
        return similar.count > 1 ? .several : similar.first.map(self.exactClaim) ?? .none
    }

    private func exactClaim(of id: String) -> Claim {
        let live = self.library.live
        let found = live.workspace.index.resolve(.id(id), from: FileKey(root: "", path: ""))
        // An ID that the workspace only keeps ready for a note isn't in its file, so nothing can link to it.
        guard found.target != .unresolved(.ambiguousID) else {
            return .several
        }
        guard let key = found.target.file, let url = live.url(for: key), found.span != nil || live.workspace.files[key]?.idInsertion == nil else {
            return .none
        }
        return .one(url, place: found.span?.start.utf8Offset)
    }

    // MARK: - Places in notes

    private func target(of part: String, in note: URL) -> NoteLinkTarget {
        guard part.isEmpty == false else {
            return .note(note, place: nil)
        }
        return self.place(of: part, in: note).map { .note(note, place: $0) } ?? .partMissing(note, part.trimmingCharacters(in: CharacterSet(charactersIn: "*# ")))
    }

    /// Finds what org does: `*Heading` by its text, `#name` by its `CUSTOM_ID`, and anything else by a `#+NAME:`, a target such as `<<name>>`, or the
    /// text of a heading.
    private func place(of part: String, in note: URL) -> Int? {
        let headings = self.library.headings(of: note)
        guard let key = self.library.live.fileKey(for: note), let file = self.library.live.workspace.files[key] else {
            return nil
        }
        if part.hasPrefix("#") == true {
            return headings.first { $0.customID == String(part.dropFirst()) }?.place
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
        return headings.first { Self.words($0.title) == words }?.place
    }

    /// The words of a heading as org compares them: without counters and priorities, and whatever the case. Emacs writes the markup of a heading into a
    /// link and Intertext leaves it out, so it doesn't count either.
    private static func words(_ heading: String) -> [String] {
        let text = heading.replacing(/\[(?:#\w+|\d*%|\d*\/\d*)\]/, with: " ").filter { "*/_+=~".contains($0) == false }
        return text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
