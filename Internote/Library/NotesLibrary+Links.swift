import Foundation
import IntertextCore
import IntertextIndex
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
        return file.document.blocks.compactMap { block in
            guard case .heading(let heading) = block, let span = heading.span else {
                return nil
            }
            let found = NoteHeading(title: heading.title.plainText, level: heading.level, place: span.start.utf8Offset, id: heading.id, customID: heading.customID)
            return (found, span)
        }
    }

    /// How a link in `origin` names a note: by its ID, or by its file when it has none, or shares it with another one. Without an origin the path starts at
    /// the notes folder.
    internal func linkTarget(to url: URL, from origin: URL?) -> String? {
        self.indexEdits()
        guard let key = self.live.fileKey(for: url), let file = self.live.workspace.files[key] else {
            return nil
        }
        if file.idInsertion == nil, let id = file.document.id, case .document(let found) = self.live.workspace.index.resolve(.id(id), from: key).target, found.file == key {
            return NoteLinks.idPrefix + id
        }
        let start = origin.flatMap { self.live.fileKey(for: $0) } ?? FileKey(root: key.root, path: "")
        return NoteLinks.filePrefix + start.relativePath(to: key)
    }

    /// The edit that gives a heading an ID, and the ID; without an edit for one that has an ID. The heading is looked for again, since its note may have
    /// changed since it was listed.
    internal func headingID(_ heading: NoteHeading, in url: URL) -> (id: String, edits: [TextReplacement])? {
        let same = self.headingBlocks(of: url).filter { $0.heading.title == heading.title && $0.heading.level == heading.level }
        guard let found = same.min(by: { abs($0.heading.place - heading.place) < abs($1.heading.place - heading.place) }), let key = self.live.fileKey(for: url) else {
            return nil
        }
        if let id = found.heading.id {
            return (id, [])
        }
        // Intertext makes the whole link; its first edit is the one that writes the ID, and the last one the link itself.
        let creation = self.live.workspace.createLink(to: .element(key, span: found.span), in: key, at: .start, label: "", kind: .link)
        return creation.map { ($0.id, $0.edits.dropLast().map { TextReplacement($0.edit) }) }
    }
}
