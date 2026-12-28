import Foundation

/// Finds the notes that go along with a message, as they are now, with edits that aren't saved yet.
@MainActor
internal struct AttachmentCollector {
    /// The most characters that notes of contexts and tags may have together, about 60,000 tokens. Models can read more, but every
    /// question costs that much again.
    internal static let standardLimit = 200_000

    /// A note as it is now.
    internal struct Found {
        internal let note: AIAttachment
        internal let isDeleted: Bool
        /// What the note itself says about its sharing; nil when the setting decides.
        internal let ownSharing: NoteSharing?
    }

    internal let library: NotesLibrary
    /// Nil without an index, in which case contexts and tags have no notes.
    internal let store: NoteIndexStore?
    internal var limit = Self.standardLimit
    /// The sharing of notes without one of their own.
    internal var standardSharing = NoteSharing.protected

    /// What the user picked by hand always goes along, whatever its size. Then come the notes of contexts and tags, the newest first, as
    /// long as there is room; one that is too long doesn't keep out the shorter ones after it. Deleted notes stay out, and private ones
    /// in every case, a selection from one included.
    internal func attachments(for sources: [AISource]) async -> AIAttachments {
        var result = AIAttachments()
        var attached: Set<URL> = []
        for source in sources {
            switch source {
                case .selection(let text, let url):
                    let title = self.library.title(of: url)
                    guard let found = await self.note(at: url, title: title, modified: nil) else {
                        result.leftOut.append(title)
                        break
                    }
                    if found.note.sharing == .private {
                        result.withheld.append(title)
                        attached.insert(url.standardizedFileURL)
                    }
                    else {
                        result.notes.append(AIAttachment(title: title, text: text, isExcerpt: true, url: url, sharing: found.note.sharing))
                    }
                case .note(let url) where attached.insert(url.standardizedFileURL).inserted == true:
                    await self.attach(url, title: self.library.title(of: url), modified: await NoteFiles.dates(of: url)?.modified, to: &result)
                case .note, .mention:
                    break
            }
        }
        var room = self.limit - result.characterCount
        for note in await self.notes(of: sources) {
            let url = self.library.folder.appending(path: note.path).standardizedFileURL
            guard attached.insert(url).inserted == true else {
                continue
            }
            // Hardly any note fits into the last bit, so the rest isn't even read.
            if room > self.limit / 100 {
                let count = result.notes.count
                await self.attach(url, title: note.title, modified: note.modified, within: room, to: &result)
                room -= result.notes[count...].reduce(0) { $0 + $1.text.count }
            }
            else {
                result.leftOut.append(note.title)
            }
        }
        return result
    }

    /// The notes with any of the contexts and tags, the newest first.
    private func notes(of sources: [AISource]) async -> [NoteSummary] {
        let queries = sources.compactMap { source -> Query? in
            guard case .mention(let mention) = source else {
                return nil
            }
            return mention.kind == .context ? .context(mention.name) : .tag(mention.name)
        }
        guard queries.isEmpty == false else {
            return []
        }
        return (try? await self.store?.notes(matching: .any(queries), limit: nil)) ?? []
    }

    /// Adds one note. With `room` it comes from a context or a tag and has to fit.
    private func attach(_ url: URL, title: String, modified: Date?, within room: Int? = nil, to result: inout AIAttachments) async -> Void {
        guard let found = await self.note(at: url, title: title, modified: modified) else {
            result.leftOut.append(title)
            return
        }
        // The index may not know yet that a note was deleted a moment ago.
        if room != nil, found.isDeleted == true {
            return
        }
        if found.note.sharing == .private {
            result.withheld.append(title)
        }
        else if let room = room, found.note.text.count > room {
            result.leftOut.append(title)
        }
        else {
            result.notes.append(found.note)
        }
    }

    /// A note as it is now, with edits that aren't saved yet; nil when it can't be read.
    internal func note(at url: URL, title: String, modified: Date?) async -> Found? {
        guard let source = await self.library.source(of: url) else {
            return nil
        }
        let text = String(decoding: source.utf8.dropFirst(NoteHeader.end(of: source)), as: UTF8.self).trimmingCharacters(in: .newlines)
        let mentions = NoteFileTags.mentions(in: source)
        let kept = mentions.filter { NoteTrash.mention.isSame(as: $0) == false }
        let names = { (kind: Mention.Kind) in kept.filter { $0.kind == kind }.map { Mention.displayName($0.name) } }
        let sharing = NoteSharing(source: source)
        let note = AIAttachment(
            title: title, text: text, contexts: names(.context), tags: names(.tag), modified: modified, url: url,
            sharing: sharing ?? self.standardSharing)
        return Found(note: note, isDeleted: kept.count < mentions.count, ownSharing: sharing)
    }
}
