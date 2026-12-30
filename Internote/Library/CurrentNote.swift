import Foundation
import IntertextCore

/// A note at one moment. Everything about it comes from the same text, so nothing of an older version, such as its title, gets mixed with it.
///
/// Whatever leaves Internote starts here: the sharing takes the file into account too, while it differs from the open note.
internal struct CurrentNote: Sendable {
    internal let url: URL
    internal let source: String
    /// The parsed source.
    internal let document: Document
    /// The text of the note's file while it is another one that the open note doesn't follow: a conflict the user hasn't settled, or a change
    /// that was made just now.
    internal let fileSource: String?

    internal var title: String {
        return NoteRecord.title(of: self.document, source: self.source, fileName: self.url.deletingPathExtension().lastPathComponent)
    }

    /// Whether nobody knows yet which text is the note's.
    internal var isUnsettled: Bool {
        return self.fileSource != nil
    }

    /// What may happen with the note when `standard` counts for texts that say nothing: of the open note and its file the stricter one.
    internal func sharing(standard: NoteSharing) -> NoteSharing {
        let own = NoteSharing(source: self.source) ?? standard
        return max(own, self.fileSource.map { NoteSharing(source: $0) ?? standard } ?? own)
    }

    /// Its text without the file's header.
    internal var body: String {
        return String(decoding: self.source.utf8.dropFirst(NoteHeader.end(of: self.source)), as: UTF8.self)
    }

    /// Whether it still has one of these contexts and tags, the way the index finds it: file tags, `#+CATEGORY:`, and those of headings.
    internal func hasAny(of mentions: [Mention]) -> Bool {
        let own = NoteFileTags.mentions(in: self.source) + NoteRecord.sourceMentions(in: self.document)
        return own.contains { name in mentions.contains(where: name.isSame) }
    }
}
