import AppKit

/// One row of the sidebar: a section heading or an entry that selects notes, with its count.
@MainActor
internal final class SidebarNode: NSObject {
    internal enum Kind: Equatable {
        case section(String)
        case entry(NoteFilter, title: String, symbol: String, count: Int)
    }

    internal let kind: Kind
    internal let children: [SidebarNode]

    internal init(_ kind: Kind, children: [SidebarNode] = []) {
        self.kind = kind
        self.children = children
    }

    /// The filter an entry selects; nil for a section.
    internal var filter: NoteFilter? {
        guard case .entry(let filter, _, _, _) = self.kind else {
            return nil
        }
        return filter
    }

    /// Library first, then contexts and tags when there are any.
    internal static func tree(_ counts: SidebarCounts) -> [SidebarNode] {
        var sections = [
            SidebarNode(
                .section(String(localized: "Library")),
                children: [
                    SidebarNode(.entry(.all, title: String(localized: "All Notes"), symbol: "tray.full", count: counts.all)),
                    SidebarNode(.entry(.inbox, title: String(localized: "Inbox"), symbol: "tray", count: counts.inbox)),
                    SidebarNode(.entry(.openTodos, title: String(localized: "Open TODOs"), symbol: "checklist", count: counts.openTodos))
                ])
        ]
        if counts.contexts.isEmpty == false {
            let entries = counts.contexts.map { SidebarNode(.entry(.context($0.name), title: $0.name, symbol: "folder", count: $0.count)) }
            sections.append(SidebarNode(.section(String(localized: "Contexts")), children: entries))
        }
        if counts.tags.isEmpty == false {
            let entries = counts.tags.map { SidebarNode(.entry(.tag($0.name), title: $0.name, symbol: "tag", count: $0.count)) }
            sections.append(SidebarNode(.section(String(localized: "Tags")), children: entries))
        }
        return sections
    }
}
