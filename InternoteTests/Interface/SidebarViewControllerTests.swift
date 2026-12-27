import AppKit
import Testing

@testable import Internote

@MainActor
struct SidebarViewControllerTests {
    static let counts = SidebarCounts(
        all: 5, inbox: 2, openTodos: 3, contexts: [NameCount(name: "Arbeit", count: 2), NameCount(name: "Haushalt", count: 1)],
        tags: [NameCount(name: "einkauf", count: 1)])
    static let first = Self.note("a.org", "Erste")
    static let second = Self.note("b.org", "Zweite")
    static let milk = OpenTodo(path: "a.org", noteTitle: "Erste", todo: NoteTodo(offset: 10, text: "Milch", state: .open), diskVersion: "v1")
    static let bread = OpenTodo(path: "a.org", noteTitle: "Erste", todo: NoteTodo(offset: 20, text: "Brot", state: .partial), diskVersion: "v1")
    static let agenda = OpenTodo(path: "b.org", noteTitle: "Zweite", todo: NoteTodo(offset: 5, text: "Agenda", state: .open), diskVersion: "v1")

    static func note(_ path: String, _ title: String) -> NoteSummary {
        return NoteSummary(
            path: path, title: title, contexts: [], tags: [], modified: Date(timeIntervalSince1970: 0), openTodos: 0, doneTodos: 0, excerpt: "")
    }

    static var content: SidebarContent {
        var content = SidebarContent(counts: Self.counts)
        content.notes = [.all: [Self.first, Self.second], .inbox: [Self.second], .context("arbeit"): [Self.first]]
        content.todos = [Self.milk, Self.bread, Self.agenda]
        return content
    }

    func titles(_ sidebar: SidebarViewController) -> [String] {
        return (0 ..< sidebar.outlineView.numberOfRows).map { row in
            let view = sidebar.outlineView.view(atColumn: 0, row: row, makeIfNecessary: true)
            return (view as? NSTableCellView)?.textField?.stringValue ?? (view as? NSButton)?.title ?? (view as? NSTextField)?.stringValue ?? "?"
        }
    }

    func node(_ sidebar: SidebarViewController, _ key: String) throws -> SidebarNode {
        return try #require(sidebar.nodes.flatMap(\.subtree).first { $0.key == key })
    }

    func row(_ sidebar: SidebarViewController, _ key: String) throws -> Int {
        return sidebar.outlineView.row(forItem: try self.node(sidebar, key))
    }

    func select(_ sidebar: SidebarViewController, _ key: String) throws {
        sidebar.outlineView.selectRowIndexes(IndexSet(integer: try self.row(sidebar, key)), byExtendingSelection: false)
    }

    @Test func entriesShowTheLibraryContextsAndTagsWithCounts() {
        let sidebar = SidebarViewController()
        sidebar.show(Self.content)
        #expect(self.titles(sidebar) == ["Library", "All Notes", "Inbox", "Open TODOs", "Contexts", "Arbeit", "Haushalt", "Tags", "einkauf"])
        let openTodos = sidebar.outlineView.view(atColumn: 0, row: 3, makeIfNecessary: true) as? SidebarEntryView
        #expect(openTodos?.countLabel.stringValue == "3")
        #expect(sidebar.outlineView.selectedRow == 1)
        #expect(sidebar.selectedFilter == .all)
    }

    @Test func emptyIndexShowsOnlyTheLibrary() {
        let sidebar = SidebarViewController()
        sidebar.show(SidebarContent())
        #expect(self.titles(sidebar) == ["Library", "All Notes", "Inbox", "Open TODOs"])
        #expect(sidebar.outlineView(sidebar.outlineView, isItemExpandable: sidebar.nodes[0].children[0]) == false)
    }

    @Test func entriesOpenToTheirNotesAndStayOpenAcrossReloads() throws {
        let sidebar = SidebarViewController()
        sidebar.show(Self.content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.openTodos)"))
        #expect(self.titles(sidebar).prefix(10) == ["Library", "All Notes", "Erste", "Zweite", "Inbox", "Open TODOs", "Erste", "Milch", "Brot", "Zweite"])
        let note = sidebar.outlineView.view(atColumn: 0, row: 2, makeIfNecessary: true) as? SidebarEntryView
        #expect(note?.badge.isHidden == true)
        sidebar.show(Self.content)
        #expect(self.titles(sidebar).prefix(4) == ["Library", "All Notes", "Erste", "Zweite"])
        sidebar.outlineView.collapseItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        #expect(sidebar.expandedKeys.contains("entry:\(NoteFilter.openTodos)") == true)
        #expect(sidebar.expandedKeys.contains("entry:\(NoteFilter.all)") == false)
        sidebar.show(Self.content)
        #expect(self.titles(sidebar).prefix(3) == ["Library", "All Notes", "Inbox"])
    }

    @Test func selectingANoteOrItsOpenItemOpensTheNote() throws {
        let sidebar = SidebarViewController()
        var opened: [String?] = []
        sidebar.onSelectNote = { opened.append($0) }
        sidebar.show(Self.content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.context("arbeit"))"))
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.openTodos)"))
        try self.select(sidebar, "entry:\(NoteFilter.inbox)")
        #expect(opened.isEmpty == true)
        #expect(sidebar.selectedFilter == .inbox)
        try self.select(sidebar, "note:\(NoteFilter.context("arbeit")):a.org")
        #expect(opened == ["a.org"])
        #expect(sidebar.selectedFilter == .context("arbeit"))
        try self.select(sidebar, "todo:b.org:5")
        #expect(opened == ["a.org", "b.org"])
        #expect(sidebar.selectedFilter == .openTodos)
        sidebar.outlineView.deselectAll(nil)
        #expect(opened == ["a.org", "b.org"])
    }

    @Test func theSelectedNoteIsFoundAgainAfterReloads() throws {
        let sidebar = SidebarViewController()
        var opened: [String] = []
        sidebar.onSelectNote = { opened.append($0) }
        sidebar.show(Self.content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.context("arbeit"))"))
        try self.select(sidebar, "note:\(NoteFilter.context("arbeit")):a.org")
        sidebar.outlineView.collapseItem(try self.node(sidebar, "entry:\(NoteFilter.context("arbeit"))"))
        sidebar.show(Self.content)
        #expect(sidebar.selectedNode?.key == "note:\(NoteFilter.context("arbeit")):a.org")
        // Its context is gone: the note is selected where it is still listed.
        var moved = Self.content
        moved.counts.contexts = []
        sidebar.show(moved)
        #expect(sidebar.selectedNode?.notePath == "a.org")
        #expect(sidebar.selectedFilter == .all)
        // A search that hides it selects the entry for now and finds the note again afterwards.
        var searching = SidebarContent(counts: Self.counts)
        searching.isSearching = true
        sidebar.show(searching)
        #expect(sidebar.selectedPath == "a.org")
        #expect(sidebar.selectedNode?.key == "entry:\(NoteFilter.all)")
        sidebar.show(moved)
        #expect(sidebar.selectedNode?.notePath == "a.org")
        #expect(opened == ["a.org"])
    }

    @Test func commandClickAndTheContextMenuOpenNewTabs() throws {
        let sidebar = SidebarViewController()
        var current: [String] = []
        var newTabs: [String] = []
        sidebar.onSelectNote = { current.append($0) }
        sidebar.onOpenInNewTab = { newTabs.append($0) }
        sidebar.show(Self.content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        let open = try #require(sidebar.outlineView.menu?.items.first)
        #expect(open.action == #selector(SidebarViewController.openInNewTab(_:)))
        #expect(sidebar.validateMenuItem(open) == false)
        sidebar.clicked(nil)
        sidebar.isCommandClick = { true }
        try self.select(sidebar, "note:\(NoteFilter.all):b.org")
        sidebar.clicked(nil)
        #expect(sidebar.validateMenuItem(open) == true)
        sidebar.openInNewTab(nil)
        #expect(current.isEmpty == true)
        #expect(newTabs == ["b.org", "b.org"])
        sidebar.isCommandClick = { false }
        sidebar.clicked(nil)
        #expect(newTabs == ["b.org", "b.org"])
    }

    @Test func doubleClicksOpenNotesInNewTabsAndToggleEntries() throws {
        let sidebar = SidebarViewController()
        var newTabs: [String] = []
        sidebar.onOpenInNewTab = { newTabs.append($0) }
        sidebar.show(Self.content)
        #expect(sidebar.outlineView.doubleAction == #selector(SidebarViewController.doubleClicked(_:)))
        sidebar.outlineView.deselectAll(nil)
        sidebar.doubleClicked(nil)
        let all = try self.node(sidebar, "entry:\(NoteFilter.all)")
        try self.select(sidebar, "entry:\(NoteFilter.all)")
        sidebar.doubleClicked(nil)
        #expect(sidebar.outlineView.isItemExpanded(all) == true)
        sidebar.doubleClicked(nil)
        #expect(sidebar.outlineView.isItemExpanded(all) == false)
        sidebar.outlineView.expandItem(all)
        try self.select(sidebar, "note:\(NoteFilter.all):b.org")
        sidebar.doubleClicked(nil)
        #expect(newTabs == ["b.org"])
    }

    @Test func commandClicksAreClicksWithCommandHeld() throws {
        func click(_ modifiers: NSEvent.ModifierFlags) -> NSEvent? {
            return NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1)
        }
        #expect(SidebarViewController.isCommandClick(click([.command])) == true)
        let release = NSEvent.mouseEvent(
            with: .leftMouseUp, location: .zero, modifierFlags: [.command], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 0)
        #expect(SidebarViewController.isCommandClick(release) == true)
        let key = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0, windowNumber: 0, context: nil, characters: "a", charactersIgnoringModifiers: "a",
            isARepeat: false, keyCode: 0)
        #expect(SidebarViewController.isCommandClick(key) == false)
        #expect(SidebarViewController.isCommandClick(click([])) == false)
        #expect(SidebarViewController.isCommandClick(nil) == false)
        #expect(SidebarViewController().isCommandClick() == false)
    }

    @Test func revealingATabsNoteSelectsItWithoutOpeningIt() throws {
        let sidebar = SidebarViewController()
        var opened: [String] = []
        sidebar.onSelectNote = { opened.append($0) }
        sidebar.show(Self.content)
        sidebar.reveal("a.org")
        #expect(sidebar.selectedPath == "a.org")
        #expect(sidebar.selectedNode?.key == "entry:\(NoteFilter.all)")
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.context("arbeit"))"))
        try self.select(sidebar, "entry:\(NoteFilter.context("arbeit"))")
        sidebar.reveal("a.org")
        #expect(sidebar.selectedNode?.key == "note:\(NoteFilter.context("arbeit")):a.org")
        sidebar.reveal("b.org")
        #expect(sidebar.selectedNode?.key == "note:\(NoteFilter.all):b.org")
        sidebar.reveal(nil)
        #expect(sidebar.selectedPath == nil)
        #expect(opened.isEmpty == true)
    }

    @Test func aGoneEntryGivesWayToAllNotes() throws {
        let sidebar = SidebarViewController()
        sidebar.show(Self.content)
        try self.select(sidebar, "entry:\(NoteFilter.tag("einkauf"))")
        sidebar.show(Self.content)
        #expect(sidebar.selectedFilter == .tag("einkauf"))
        sidebar.show(SidebarContent(counts: SidebarCounts(all: 1)))
        #expect(sidebar.selectedFilter == .all)
        #expect(sidebar.outlineView.selectedRow == 1)
    }

    @Test func searchingOpensEntriesWithMatchesAndCountsThem() throws {
        let sidebar = SidebarViewController()
        var content = SidebarContent(counts: Self.counts)
        content.notes = [.all: [Self.first], .openTodos: [Self.second]]
        content.isSearching = true
        sidebar.show(content)
        #expect(self.titles(sidebar).prefix(6) == ["Library", "All Notes", "Erste", "Inbox", "Open TODOs", "Zweite"])
        let all = sidebar.outlineView.view(atColumn: 0, row: 1, makeIfNecessary: true) as? SidebarEntryView
        #expect(all?.countLabel.stringValue == "1")
        #expect(sidebar.expandedKeys.isEmpty == true)
    }

    /// The shortest of three runs, so a busy machine matters less.
    static func time(_ work: () -> Void) -> Duration {
        return (0 ..< 3).map { _ in ContinuousClock().measure(work) }.min() ?? .zero
    }

    @Test func theTreeOfOpenItemsGrowsWithTheirNumber() {
        let content = { (count: Int) in
            var content = SidebarContent()
            content.todos = (0 ..< count).map { index in
                // Two items in each note.
                let todo = NoteTodo(offset: index % 2, text: "x", state: .open)
                return OpenTodo(path: "notes/some-note-\(index / 2).org", noteTitle: "\(index / 2)", todo: todo, diskVersion: "v1")
            }
            return content
        }
        let entry = SidebarNode.tree(content(6))[0].children[2]
        #expect(entry.children.map(\.notePath) == ["notes/some-note-0.org", "notes/some-note-1.org", "notes/some-note-2.org"])
        #expect(entry.children.map { $0.children.compactMap(\.notePath).count } == [2, 2, 2])
        let few = content(1_000)
        let many = content(8_000)
        // Eight times the items take about eight times as long; comparing each with each would take 64 times.
        #expect(Self.time { _ = SidebarNode.tree(many) } < Self.time { _ = SidebarNode.tree(few) } * 24)
    }

    @Test func checkboxesTickOpenItems() throws {
        let sidebar = SidebarViewController()
        var toggled: [OpenTodo] = []
        sidebar.onToggle = { toggled.append($0) }
        sidebar.show(Self.content)
        // Loading the view chooses the size from System Settings, which differs between Macs.
        sidebar.outlineView.rowSizeStyle = .small
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.openTodos)"))
        let row = try #require(sidebar.outlineView.view(atColumn: 0, row: try self.row(sidebar, "todo:a.org:20"), makeIfNecessary: true) as? SidebarTodoView)
        let entry = sidebar.outlineView.view(atColumn: 0, row: try self.row(sidebar, "entry:\(NoteFilter.all)"), makeIfNecessary: true) as? NSTableCellView
        #expect(row.textField?.stringValue == "Brot")
        #expect(row.textField?.font?.pointSize == entry?.textField?.font?.pointSize)
        #expect(row.textField?.font?.pointSize == sidebar.rowFont.pointSize)
        #expect(row.checkbox.title == "")
        #expect(row.checkbox.accessibilityLabel() == "Brot")
        #expect(row.checkbox.controlSize == .small)
        let bread = row.checkbox
        #expect(bread.state == .mixed)
        sidebar.toggle(bread)
        sidebar.toggle(SidebarTodoButton())
        #expect(toggled == [Self.bread])
    }

    @Test func deleteMovesTheSelectedNoteOnly() throws {
        let sidebar = SidebarViewController()
        var deleted: [String] = []
        sidebar.onDelete = { path, isTrashed in
            #expect(isTrashed == false)
            deleted.append(path)
        }
        sidebar.show(Self.content)
        let delete = NSMenuItem(title: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        #expect(sidebar.validateMenuItem(delete) == false)
        #expect(sidebar.validateMenuItem(NSMenuItem(title: "Other", action: #selector(NSText.selectAll(_:)), keyEquivalent: "")) == true)
        sidebar.delete(nil)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        try self.select(sidebar, "note:\(NoteFilter.all):b.org")
        #expect(sidebar.validateMenuItem(delete) == true)
        let key = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\u{7F}",
                charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51))
        sidebar.outlineView.keyDown(with: key)
        #expect(deleted == ["b.org"])
        let other = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "x", charactersIgnoringModifiers: "x",
                isARepeat: false, keyCode: 7))
        sidebar.outlineView.keyDown(with: other)
        #expect(deleted == ["b.org"])
    }

    @Test func theTrashDeletesForGoodAndPutsBack() throws {
        let sidebar = SidebarViewController()
        var deleted: [String] = []
        var restored: [String] = []
        sidebar.onDelete = { path, isTrashed in deleted.append("\(path) \(isTrashed)") }
        sidebar.onPutBack = { restored.append($0) }
        var content = Self.content
        content.counts.contexts.append(NameCount(name: "Trash", count: 1))
        content.notes[.trash] = [try #require(Self.content.notes[.all]?.first)]
        let path = try #require(content.notes[.trash]?.first?.path)
        sidebar.show(content)
        let trash = try self.node(sidebar, "entry:\(NoteFilter.trash)")
        #expect(trash.kind == .entry(.trash, title: "Trash", symbol: "trash", count: 1))
        let item = try #require(sidebar.outlineView.menu?.item(withTitle: "Put Back"))
        sidebar.putBack(item)
        #expect(sidebar.validateMenuItem(item) == false)
        sidebar.outlineView.expandItem(trash)
        try self.select(sidebar, "note:\(NoteFilter.trash):\(path)")
        #expect(sidebar.validateMenuItem(item) == true)
        sidebar.putBack(item)
        sidebar.delete(nil)
        #expect(restored == [path])
        #expect(deleted == ["\(path) true"])
        // Once released, the note isn't looked for elsewhere: its entry is selected.
        sidebar.releaseSelectedNote()
        content.notes[.trash] = []
        sidebar.show(content)
        #expect(sidebar.selectedNode?.key == "entry:\(NoteFilter.trash)")
    }

    @Test func rowFontFollowsTheSidebarSize() {
        let sidebar = SidebarViewController()
        sidebar.show(Self.content)
        sidebar.outlineView.rowSizeStyle = .small
        #expect(sidebar.rowFont.pointSize == 11)
        sidebar.outlineView.rowSizeStyle = .medium
        #expect(sidebar.rowFont.pointSize == 13)
        sidebar.outlineView.rowSizeStyle = .large
        #expect(sidebar.rowFont.pointSize == 15)
    }

    @Test func sectionsCannotBeSelected() {
        let sidebar = SidebarViewController()
        sidebar.show(Self.content)
        #expect(sidebar.outlineView(sidebar.outlineView, shouldSelectItem: sidebar.nodes[0]) == false)
        #expect(sidebar.outlineView(sidebar.outlineView, isGroupItem: sidebar.nodes[0]) == true)
        #expect(sidebar.outlineView(sidebar.outlineView, shouldSelectItem: sidebar.nodes[0].children[0]) == true)
        #expect(sidebar.outlineView(sidebar.outlineView, viewFor: nil, item: "not a node") == nil)
    }

    @Test func partsAreBuiltInCodeAndCallbacksDefaultToNothing() {
        #expect(SidebarEntryView(coder: NSCoder()) == nil)
        #expect(SidebarSectionView(coder: NSCoder()) == nil)
        #expect(SidebarTodoView(coder: NSCoder()) == nil)
        #expect(SidebarEntryView(title: "Leer", symbol: "tray", count: 0).badge.isHidden == true)
        #expect(SidebarEntryView(title: "Voll", symbol: "tray", count: 3).badge.isHidden == false)
        let badge = SidebarBadgeView()
        badge.wantsLayer = true
        #expect(badge.wantsUpdateLayer == true)
        badge.updateLayer()
        #expect(badge.layer?.cornerRadius == 9)
        #expect(SidebarNode(.section("x")).filter == nil)
        #expect(SidebarNode(.section("x")).notePath == nil)
        let sidebar = SidebarViewController()
        sidebar.onSelectNote("a.org")
        sidebar.onOpenInNewTab("a.org")
        sidebar.onToggle(Self.milk)
        sidebar.onDelete("a.org", false)
        sidebar.onPutBack("a.org")
    }

    @Test func underscoresInNamesShowAsSpaces() {
        let counts = SidebarCounts(all: 1, contexts: [NameCount(name: "Garden_Work", count: 1)], tags: [NameCount(name: "non_vegan", count: 1), NameCount(name: "non-dairy", count: 1)])
        let entries = SidebarNode.tree(SidebarContent(counts: counts)).dropFirst().flatMap(\.children)
        let titles = entries.map { node -> String in
            guard case .entry(_, let title, _, _) = node.kind else {
                return ""
            }
            return title
        }
        #expect(titles == ["Garden Work", "non vegan", "non dairy"])
        #expect(entries.first?.filter == .context("garden_work"))
    }
}
