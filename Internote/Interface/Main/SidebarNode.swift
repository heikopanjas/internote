import AppKit

/// One row of the sidebar tree: a section heading, an entry that selects notes, a note under an entry, or an open item
/// under its note in Open TODOs.
@MainActor
internal final class SidebarNode: NSObject {
    internal enum Kind: Equatable {
        case section(String)
        case entry(NoteFilter, title: String, symbol: String, count: Int)
        case note(path: String, title: String, in: NoteFilter)
        case todo(OpenTodo)
    }

    internal let kind: Kind
    internal let children: [SidebarNode]
    internal private(set) weak var parent: SidebarNode?

    internal init(_ kind: Kind, children: [SidebarNode] = []) {
        self.kind = kind
        self.children = children
        super.init()
        for child in children {
            child.parent = self
        }
    }

    /// The entry's filter, or the filter of the entry a note or open item is under; nil for a section.
    internal var filter: NoteFilter? {
        switch self.kind {
            case .section:
                return nil
            case .entry(let filter, _, _, _), .note(_, _, let filter):
                return filter
            case .todo:
                return .openTodos
        }
    }

    /// The note a note row or an open item belongs to.
    internal var notePath: String? {
        switch self.kind {
            case .note(let path, _, _):
                return path
            case .todo(let todo):
                return todo.path
            default:
                return nil
        }
    }

    /// Identifies the row across reloads, which build new nodes.
    internal var key: String {
        switch self.kind {
            case .section(let title):
                return "section:\(title)"
            case .entry(let filter, _, _, _):
                return "entry:\(filter)"
            case .note(let path, _, let filter):
                return "note:\(filter):\(path)"
            case .todo(let todo):
                return "todo:\(todo.path):\(todo.todo.offset)"
        }
    }

    /// The node and everything under it, depth first.
    internal var subtree: [SidebarNode] {
        return [self] + self.children.flatMap(\.subtree)
    }

    /// Library first, then contexts and tags when there are any; each entry holds its notes.
    internal static func tree(_ content: SidebarContent) -> [SidebarNode] {
        let counts = content.counts
        var sections = [
            SidebarNode(
                .section(String(localized: "Library")),
                children: [
                    self.entry(.all, title: String(localized: "All Notes"), symbol: "tray.full", count: counts.all, content: content),
                    self.entry(.inbox, title: String(localized: "Inbox"), symbol: "tray", count: counts.inbox, content: content),
                    self.entry(.openTodos, title: String(localized: "Open TODOs"), symbol: "checklist", count: counts.openTodos, content: content)
                ])
        ]
        if counts.contexts.isEmpty == false {
            let entries = counts.contexts.map {
                self.entry(.context($0.key), title: Mention.displayName($0.name), symbol: $0.key == NoteTrash.key ? "trash" : "at", count: $0.count, content: content)
            }
            sections.append(SidebarNode(.section(String(localized: "Contexts")), children: entries))
        }
        if counts.tags.isEmpty == false {
            let entries = counts.tags.map { self.entry(.tag($0.key), title: Mention.displayName($0.name), symbol: "tag", count: $0.count, content: content) }
            sections.append(SidebarNode(.section(String(localized: "Tags")), children: entries))
        }
        return sections
    }

    private static func entry(_ filter: NoteFilter, title: String, symbol: String, count: Int, content: SidebarContent) -> SidebarNode {
        let children: [SidebarNode]
        if filter == .openTodos, let todos = content.todos {
            // The index lists the items of a note together.
            var notes: [[OpenTodo]] = []
            for todo in todos {
                if notes.last?.first?.path == todo.path {
                    notes[notes.count - 1].append(todo)
                }
                else {
                    notes.append([todo])
                }
            }
            children = notes.map { items in
                return SidebarNode(.note(path: items[0].path, title: items[0].noteTitle, in: filter), children: items.map { SidebarNode(.todo($0)) })
            }
        }
        else {
            children = content.notes[filter, default: []].map { SidebarNode(.note(path: $0.path, title: $0.title, in: filter)) }
        }
        let shown = content.isSearching == true ? children.count : count
        return SidebarNode(.entry(filter, title: title, symbol: symbol, count: shown), children: children)
    }
}
