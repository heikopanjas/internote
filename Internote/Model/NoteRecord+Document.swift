import Foundation
import IntertextCore

extension NoteRecord {
    /// Extracts what the index stores from a note's parsed document.
    ///
    /// The title is `#+TITLE:`, else the first heading's text, else the first line, else the file name.
    /// The contexts are the file tags with a leading `@` and `#+CATEGORY:`; the tags are the other file tags and every
    /// heading's, without repeats ignoring case. `@` and `#` in the title and the text are ordinary text. Checklist items and
    /// `TODO` or `DONE` headings become todos. `:CREATED:` gives the creation date, else the file's.
    internal init(path: String, document: Document, dates: NoteFileDates, diskVersion: String) {
        let fields = document.metadata.fields
        let body = document.plainText
        let headings = Self.headings(in: document.blocks)
        let fileName = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        let candidates = [fields["title"], headings.first?.title.plainText, body.split(separator: "\n", maxSplits: 1).first.map(String.init)]
        let title = candidates.lazy.compactMap(Self.trimmed).first
        let mentions = document.metadata.tags.map { Mention(orgTag: $0) } + Self.sourceMentions(in: document)
        let names = { (kind: Mention.Kind) in Mention.unique(mentions.filter { $0.kind == kind }.map(\.name)) }
        self.init(
            path: path, id: document.id, title: title ?? fileName, contexts: names(.context),
            created: fields["created"].flatMap { OrgTimestamp.date(from: $0) } ?? dates.created, modified: dates.modified,
            diskVersion: diskVersion, tags: names(.tag),
            todos: Self.todos(in: document.blocks), body: body)
    }

    /// The contexts and tags only the source sets: `#+CATEGORY:`, a context, and the tags of the headings.
    internal static func sourceMentions(in document: Document) -> [Mention] {
        let category = [Self.trimmed(document.metadata.fields["category"])].compactMap(\.self).map { Mention(kind: .context, name: $0) }
        return category + Self.headings(in: document.blocks).flatMap(\.tags).map { Mention(orgTag: $0) }
    }

    private static func headings(in blocks: [Block]) -> [Heading] {
        return blocks.compactMap { block in
            guard case .heading(let heading) = block else {
                return nil
            }
            return heading
        }
    }

    private static func trimmed(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespaces)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    private static func todos(in blocks: [Block]) -> [NoteTodo] {
        return blocks.flatMap { block -> [NoteTodo] in
            switch block {
                case .heading(let heading):
                    // The keyword follows the stars and one space.
                    let state: [String: TodoState] = ["TODO": .open, "DONE": .done]
                    guard let keyword = heading.todoKeyword, let todoState = state[keyword], let start = heading.span?.start.utf8Offset else {
                        return []
                    }
                    return [NoteTodo(offset: start + heading.level + 1, text: heading.title.plainText, state: todoState)]
                case .list(let list):
                    return list.items.flatMap(Self.todos(in:))
                case .quote(let children):
                    return Self.todos(in: children)
                default:
                    return []
            }
        }
    }

    private static func state(of checkbox: CheckboxState) -> TodoState {
        switch checkbox {
            case .unchecked:
                return .open
            case .checked:
                return .done
            case .partial:
                return .partial
        }
    }

    private static func todos(in item: ListItem) -> [NoteTodo] {
        var todos: [NoteTodo] = []
        if let checkbox = item.checkbox, let span = item.checkboxSpan {
            let text = item.blocks.lazy.compactMap { block -> String? in
                guard case .paragraph(let paragraph) = block else {
                    return nil
                }
                return paragraph.inlines.plainText
            }
            todos.append(NoteTodo(offset: span.start.utf8Offset, text: text.first ?? "", state: Self.state(of: checkbox)))
        }
        return todos + Self.todos(in: item.blocks)
    }
}
