import AppKit
import Testing

@testable import Internote

@MainActor
struct SidebarViewControllerTests {
    static let counts = SidebarCounts(
        all: 5, inbox: 2, openTodos: 3, contexts: [NameCount(name: "Arbeit", count: 2), NameCount(name: "Haushalt", count: 1)],
        tags: [NameCount(name: "einkauf", count: 1)])

    func titles(_ sidebar: SidebarViewController) -> [String] {
        return (0 ..< sidebar.outlineView.numberOfRows).map { row in
            let view = sidebar.outlineView.view(atColumn: 0, row: row, makeIfNecessary: true)
            return (view as? NSTableCellView)?.textField?.stringValue ?? (view as? NSTextField)?.stringValue ?? "?"
        }
    }

    @Test func entriesShowTheLibraryContextsAndTagsWithCounts() {
        let sidebar = SidebarViewController()
        sidebar.show(Self.counts)
        #expect(self.titles(sidebar) == ["Library", "All Notes", "Inbox", "Open TODOs", "Contexts", "Arbeit", "Haushalt", "Tags", "einkauf"])
        let openTodos = sidebar.outlineView.view(atColumn: 0, row: 3, makeIfNecessary: true) as? SidebarEntryView
        #expect(openTodos?.countLabel.stringValue == "3")
        #expect(sidebar.outlineView.selectedRow == 1)
        #expect(sidebar.selectedFilter == .all)
    }

    @Test func emptyIndexShowsOnlyTheLibrary() {
        let sidebar = SidebarViewController()
        sidebar.show(SidebarCounts())
        #expect(self.titles(sidebar) == ["Library", "All Notes", "Inbox", "Open TODOs"])
    }

    @Test func selectingAnEntryReportsItsFilterOnce() {
        let sidebar = SidebarViewController()
        var selected: [NoteFilter] = []
        sidebar.onSelect = { selected.append($0) }
        sidebar.show(Self.counts)
        sidebar.outlineView.selectRowIndexes(IndexSet(integer: 6), byExtendingSelection: false)
        sidebar.outlineView.selectRowIndexes(IndexSet(integer: 6), byExtendingSelection: false)
        sidebar.outlineView.deselectAll(nil)
        #expect(selected == [.context("Haushalt")])
        #expect(sidebar.selectedFilter == .context("Haushalt"))
    }

    @Test func sectionsCannotBeSelected() {
        let sidebar = SidebarViewController()
        sidebar.show(Self.counts)
        #expect(sidebar.outlineView(sidebar.outlineView, shouldSelectItem: sidebar.nodes[0]) == false)
        #expect(sidebar.outlineView(sidebar.outlineView, isGroupItem: sidebar.nodes[0]) == true)
        #expect(sidebar.outlineView(sidebar.outlineView, shouldSelectItem: sidebar.nodes[0].children[0]) == true)
        #expect(sidebar.outlineView(sidebar.outlineView, viewFor: nil, item: "not a node") == nil)
    }

    @Test func selectionSurvivesReloadsUntilItsEntryIsGone() {
        let sidebar = SidebarViewController()
        sidebar.show(Self.counts)
        sidebar.outlineView.selectRowIndexes(IndexSet(integer: 8), byExtendingSelection: false)
        sidebar.show(Self.counts)
        #expect(sidebar.selectedFilter == .tag("einkauf"))
        #expect(sidebar.outlineView.selectedRow == 8)
        sidebar.show(SidebarCounts(all: 1))
        #expect(sidebar.selectedFilter == .all)
        #expect(sidebar.outlineView.selectedRow == 1)
    }

    @Test func entryViewIsBuiltInCode() {
        #expect(SidebarEntryView(coder: NSCoder()) == nil)
        #expect(SidebarNode(.section("x")).filter == nil)
    }
}
