import Foundation

/// Finds the notes that go along with a message, as they are now, with edits that aren't saved yet.
@MainActor
internal struct AttachmentCollector {
    /// The most characters that notes of contexts and tags may have together, about 60,000 tokens. Models can read more, but every
    /// question costs that much again.
    internal static let standardLimit = 200_000

    /// A note as it is now.
    internal struct Found: Equatable {
        internal let note: AIAttachment
        internal let isDeleted: Bool
        /// Whether the note itself says that anyone may read it, not only the setting.
        internal let isMarkedPublic: Bool
        /// Whether its file has another text than the open note, so nobody knows yet which one counts. Such a note doesn't go along.
        internal let isUnsettled: Bool
    }

    internal let library: NotesLibrary
    /// Nil without an index, in which case nobody knows the notes of contexts and tags.
    internal let store: NoteIndexStore?
    internal var limit = Self.standardLimit
    /// The sharing of notes without one of their own.
    internal var standardSharing = NoteSharing.protected

    /// What the user picked by hand goes along whatever its size. Then come the notes of contexts and tags, the newest first, as
    /// long as there is room; one that is too long doesn't keep out the shorter ones after it. Deleted and private notes
    /// stay out in every case, also when they were picked by hand, a selection from one included. Of a note with something selected only that goes along, whatever contexts and tags the note has: the
    /// user chose a part of it. Notes stay out too whose file has another text than the open note, and a selection from a text
    /// that isn't there anymore.
    internal func attachments(for sources: [AISource]) async -> AIAttachments {
        var result = AIAttachments()
        var attached: Set<URL> = []
        var excerpted: Set<URL> = []
        for source in sources {
            switch source {
                case .selection(let text, let shown, let url):
                    excerpted.insert(url.standardizedFileURL)
                    guard let current = await self.library.current(url) else {
                        result.leftOut.append(self.library.title(of: url))
                        break
                    }
                    let found = self.found(current, modified: nil)
                    let note = found.note
                    if note.sharing == .private {
                        result.withheld.append(note.title)
                        attached.insert(current.url)
                    }
                    else if found.isDeleted == true {
                        result.deleted.append(note.title)
                        attached.insert(current.url)
                    }
                    else if current.isUnsettled == true || current.source.utf8.suffix(shown.utf8.count).elementsEqual(shown.utf8) == false {
                        result.leftOut.append(note.title)
                    }
                    else {
                        result.notes.append(AIAttachment(title: note.title, text: text, isExcerpt: true, url: url, sharing: note.sharing))
                    }
                case .note(let url) where attached.insert(url.standardizedFileURL).inserted == true:
                    await self.attach(url, to: &result)
                case .note, .mention:
                    break
            }
        }
        let mentions = sources.compactMap { source -> Mention? in
            guard case .mention(let mention) = source else {
                return nil
            }
            return mention
        }
        var room = self.limit - result.characterCount
        guard let tagged = await self.notes(with: mentions) else {
            result.unsearched = mentions
            return result
        }
        for note in tagged {
            let url = self.library.folder.appending(path: note.path).standardizedFileURL
            guard excerpted.contains(url) == false, attached.insert(url).inserted == true else {
                continue
            }
            // Hardly any note fits into the last bit, so the rest isn't even read.
            if room > self.limit / 100 {
                let count = result.notes.count
                await self.attach(url, foundBy: mentions, within: room, to: &result)
                room -= result.notes[count...].reduce(0) { $0 + $1.text.count }
            }
            else {
                result.leftOut.append(note.title)
            }
        }
        return result
    }

    /// The notes with any of the contexts and tags, the newest first; nil when the index can't say.
    private func notes(with mentions: [Mention]) async -> [NoteSummary]? {
        guard mentions.isEmpty == false else {
            return []
        }
        let queries = mentions.map { $0.kind == .context ? Query.context($0.name) : .tag($0.name) }
        return try? await self.store?.notes(matching: .any(queries), limit: nil)
    }

    /// Adds one note. With `mentions` it comes from one of these contexts and tags and has to fit into `room`.
    private func attach(_ url: URL, foundBy mentions: [Mention]? = nil, within room: Int = .max, to result: inout AIAttachments) async -> Void {
        let modified = await Self.modified(url)
        guard let current = await self.library.current(url) else {
            result.leftOut.append(self.library.title(of: url))
            return
        }
        let found = self.found(current, modified: modified)
        // The index may not know yet that a note was deleted, or lost the context or the tag, a moment ago.
        if let mentions = mentions, found.isDeleted == true || current.hasAny(of: mentions) == false {
            return
        }
        if found.note.sharing == .private {
            result.withheld.append(found.note.title)
        }
        else if found.isDeleted == true {
            result.deleted.append(found.note.title)
        }
        else if found.isUnsettled == true || found.note.text.count > room {
            result.leftOut.append(found.note.title)
        }
        else {
            result.notes.append(found.note)
        }
    }

    /// A note as it is now, with edits that aren't saved yet; nil when it can't be read.
    internal func note(at url: URL) async -> Found? {
        let modified = await Self.modified(url)
        return await self.library.current(url).map { self.found($0, modified: modified) }
    }

    private func found(_ current: CurrentNote, modified: Date?) -> Found {
        let mentions = NoteFileTags.mentions(in: current.source)
        let kept = mentions.filter { NoteTrash.mention.isSame(as: $0) == false }
        let names = { (kind: Mention.Kind) in kept.filter { $0.kind == kind }.map { Mention.displayName($0.name) } }
        let note = AIAttachment(
            title: current.title, text: current.body.trimmingCharacters(in: .newlines), contexts: names(.context), tags: names(.tag), modified: modified, url: current.url,
            sharing: current.sharing(standard: self.standardSharing))
        return Found(
            note: note, isDeleted: kept.count < mentions.count, isMarkedPublic: current.sharing(standard: .private) == .public, isUnsettled: current.isUnsettled)
    }

    /// The day the note changed last, which is all a model gets: saving the note once more makes no other attachment of it.
    private static func modified(_ url: URL) async -> Date? {
        return await NoteFiles.dates(of: url).map { Calendar.current.startOfDay(for: $0.modified) }
    }
}
