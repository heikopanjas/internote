import Foundation
import IntertextCore
import IntertextIndex
import IntertextOrg
import IntertextText
import IntertextWorkspace

/// What links to notes and their headings need.
extension NotesLibrary {
    /// The headings of a note as it is now, with the edits that aren't saved yet.
    internal func headings(of url: URL) -> [NoteHeading] {
        self.indexEdits()
        return self.headingBlocks(of: url).map(\.heading)
    }

    private func headingBlocks(of url: URL) -> [(heading: NoteHeading, span: SourceSpan)] {
        guard let key = self.live.fileKey(for: url), let file = self.live.workspace.files[key] else {
            return []
        }
        let version = NoteFiles.version(of: Data(file.tree.source.utf8))
        return file.document.blocks.compactMap { block in
            guard case .heading(let heading) = block, let span = heading.span else {
                return nil
            }
            let found = NoteHeading(
                title: heading.title.plainText, level: heading.level, place: span.start.utf8Offset, id: heading.id, customID: heading.customID, version: version)
            return (found, span)
        }
    }

    /// How a link in `origin` names a note: by its ID, or by its file when it has none, shares it with another one, or has one with two colons, after which
    /// Emacs reads a part of the note. Without an origin the path starts at the notes folder. Nil when org has no way to write the path.
    internal func linkTarget(to url: URL, from origin: URL?) -> String? {
        self.indexEdits()
        guard let key = self.live.fileKey(for: url), let file = self.live.workspace.files[key] else {
            return nil
        }
        if file.idInsertion == nil, let id = file.document.id, id.contains("::") == false, case .document(let found) = self.live.workspace.index.resolve(.id(id), from: key).target,
            found.file == key
        {
            return OrgLinkEscape.escaped(NoteLinks.idPrefix + id)
        }
        let start = origin.flatMap { self.live.fileKey(for: $0) } ?? FileKey(root: key.root, path: "")
        let path = start.relativePath(to: key)
        return path.contains("::") == true ? nil : OrgLinkEscape.escaped(NoteLinks.filePrefix + path)
    }

    /// The edit that gives a heading an ID, and the ID; without an edit for one that has an ID. A heading with an ID is found by it, wherever it is now.
    /// Any other counts only while the note is as it was when it was listed: another heading may have the same text and stand where it was.
    /// - Throws: `LibraryError.noteChanged` when it can't be found surely, and `LibraryError.unusableID` when no link could lead to it.
    internal func headingID(_ heading: NoteHeading, in url: URL) throws(LibraryError) -> (id: String, edits: [TextReplacement]) {
        let found = self.headingBlocks(of: url).filter { $0.heading == heading || (heading.id != nil && $0.heading.id == heading.id) }
        guard found.count <= 1 else {
            // Its ID is there more than once in the note, so no link could lead to this one.
            throw .unusableID
        }
        guard found.count == 1, let key = self.live.fileKey(for: url) else {
            throw .noteChanged(url)
        }
        // Intertext makes the whole link; its first edit is the one that writes the ID, and the last one the link itself.
        guard let creation = self.live.workspace.createLink(to: .element(key, span: found[0].span), in: key, at: .start, label: "", kind: .link) else {
            throw .unusableID
        }
        return (creation.id, creation.edits.dropLast().map { TextReplacement($0.edit) })
    }
}
