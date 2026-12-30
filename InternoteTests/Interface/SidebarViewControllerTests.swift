import AppKit
import IntertextHost
import Testing

@testable import Internote

@MainActor
struct SidebarViewControllerTests {
    static let counts = SidebarCounts(
        all: 5, inbox: 2, contexts: [NameCount(name: "Arbeit", count: 2), NameCount(name: "Haushalt", count: 1)],
        tags: [NameCount(name: "einkauf", count: 1)])
    static let first = Self.note("a.org", "Erste")
    static let second = Self.note("b.org", "Zweite")

    static func note(_ path: String, _ title: String, sharing: NoteSharing? = nil) -> NoteSummary {
        return NoteSummary(
            path: path, title: title, contexts: [], tags: [], modified: Date(timeIntervalSince1970: 0), sharing: sharing, version: DiskVersion(title), excerpt: "")
    }

    static var content: SidebarContent {
        var content = SidebarContent(counts: Self.counts)
        content.notes = [.all: [Self.first, Self.second], .inbox: [Self.second], .context("arbeit"): [Self.first]]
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
        #expect(self.titles(sidebar) == ["Library", "All Notes", "Inbox", "Contexts", "Arbeit", "Haushalt", "Tags", "einkauf"])
        let inbox = sidebar.outlineView.view(atColumn: 0, row: 2, makeIfNecessary: true) as? SidebarEntryView
        #expect(inbox?.countLabel.stringValue == "2")
        #expect(sidebar.outlineView.selectedRow == 1)
        #expect(sidebar.selectedFilter == .all)
    }

    @Test func emptyIndexShowsOnlyTheLibrary() {
        let sidebar = SidebarViewController()
        sidebar.show(SidebarContent())
        #expect(self.titles(sidebar) == ["Library", "All Notes", "Inbox"])
        #expect(sidebar.outlineView(sidebar.outlineView, isItemExpandable: sidebar.nodes[0].children[0]) == false)
    }

    @Test func entriesOpenToTheirNotesAndStayOpenAcrossReloads() throws {
        let sidebar = SidebarViewController()
        sidebar.show(Self.content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.inbox)"))
        #expect(self.titles(sidebar).prefix(6) == ["Library", "All Notes", "Erste", "Zweite", "Inbox", "Zweite"])
        let note = sidebar.outlineView.view(atColumn: 0, row: 2, makeIfNecessary: true) as? SidebarEntryView
        #expect(note?.badge.isHidden == true)
        sidebar.show(Self.content)
        #expect(self.titles(sidebar).prefix(4) == ["Library", "All Notes", "Erste", "Zweite"])
        sidebar.outlineView.collapseItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        #expect(sidebar.expandedKeys.contains("entry:\(NoteFilter.inbox)") == true)
        #expect(sidebar.expandedKeys.contains("entry:\(NoteFilter.all)") == false)
        sidebar.show(Self.content)
        #expect(self.titles(sidebar).prefix(3) == ["Library", "All Notes", "Inbox"])
    }

    @Test func selectingANoteOpensIt() throws {
        let sidebar = SidebarViewController()
        var opened: [String?] = []
        sidebar.onSelectNote = { opened.append($0) }
        sidebar.show(Self.content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.context("arbeit"))"))
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        try self.select(sidebar, "entry:\(NoteFilter.inbox)")
        #expect(opened.isEmpty == true)
        #expect(sidebar.selectedFilter == .inbox)
        try self.select(sidebar, "note:\(NoteFilter.context("arbeit")):a.org")
        #expect(opened == ["a.org"])
        #expect(sidebar.selectedFilter == .context("arbeit"))
        try self.select(sidebar, "note:\(NoteFilter.all):b.org")
        #expect(opened == ["a.org", "b.org"])
        #expect(sidebar.selectedFilter == .all)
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
        content.notes = [.all: [Self.first], .inbox: [Self.second]]
        content.isSearching = true
        sidebar.show(content)
        #expect(self.titles(sidebar).prefix(5) == ["Library", "All Notes", "Erste", "Inbox", "Zweite"])
        let all = sidebar.outlineView.view(atColumn: 0, row: 1, makeIfNecessary: true) as? SidebarEntryView
        #expect(all?.countLabel.stringValue == "1")
        #expect(sidebar.expandedKeys.isEmpty == true)
    }

    @Test func deleteMovesTheSelectedNoteOnly() throws {
        let sidebar = SidebarViewController()
        var deleted: [String] = []
        sidebar.onDelete = { path, version in
            #expect(version == nil)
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
        sidebar.onDelete = { path, version in deleted.append("\(path) \(version?.value ?? "")") }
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
        #expect(deleted == ["a.org Erste"])
        // Once released, the note isn't looked for elsewhere: its entry is selected.
        sidebar.releaseSelectedNote()
        content.notes[.trash] = []
        sidebar.show(content)
        #expect(sidebar.selectedNode?.key == "entry:\(NoteFilter.trash)")
    }

    @Test func notesWithASharingOfTheirOwnHaveALock() throws {
        let sidebar = SidebarViewController()
        var content = Self.content
        content.notes[.all] = [Self.first, Self.note("c.org", "Dritte", sharing: .private)]
        sidebar.show(content)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        try self.select(sidebar, "note:\(NoteFilter.all):c.org")
        let rows = {
            return ["a.org", "c.org"].map { path -> SidebarEntryView? in
                let node = sidebar.nodes.flatMap(\.subtree).first { $0.key == "note:\(NoteFilter.all):\(path)" }
                return sidebar.outlineView.view(atColumn: 0, row: sidebar.outlineView.row(forItem: node), makeIfNecessary: true) as? SidebarEntryView
            }
        }
        #expect(rows().map { $0?.lock.isHidden } == [true, true])
        sidebar.showsSharing = true
        #expect(rows().map { $0?.lock.isHidden } == [true, false])
        #expect(rows().last??.lock.toolTip == "Sharing: Private")
        #expect(rows().last??.lock.image?.accessibilityDescription == "Sharing: Private")
        // The selection stays.
        #expect(sidebar.selectedNode?.notePath == "c.org")
        sidebar.showsSharing = false
        #expect(rows().map { $0?.lock.isHidden } == [true, true])
    }

    @Test func theContextMenuGivesANoteASharing() throws {
        let sidebar = SidebarViewController()
        sidebar.onSetSharing("a.org", nil)
        var chosen: [String] = []
        sidebar.onSetSharing = { path, sharing in chosen.append("\(path) \(sharing?.rawValue ?? "-")") }
        var content = Self.content
        content.notes[.all] = [Self.note("c.org", "Dritte", sharing: .private)]
        sidebar.show(content)
        let items = try #require(sidebar.outlineView.menu?.item(withTitle: "Sharing")?.submenu?.items).filter { $0.isSeparatorItem == false }
        #expect(items.map(\.title) == ["Public", "Protected", "Private", "Use Default"])
        // An entry is no note.
        #expect(items.contains(where: sidebar.validateMenuItem) == false)
        #expect(items.allSatisfy { $0.state == .off } == true)
        sidebar.setSharing(items[0])
        #expect(chosen.isEmpty == true)
        sidebar.outlineView.expandItem(try self.node(sidebar, "entry:\(NoteFilter.all)"))
        try self.select(sidebar, "note:\(NoteFilter.all):c.org")
        #expect(items.allSatisfy(sidebar.validateMenuItem) == true)
        #expect(items.map(\.state) == [.off, .off, .on, .off])
        for item in items {
            NSApplication.shared.sendAction(try #require(item.action), to: item.target, from: item)
        }
        #expect(chosen == ["c.org public", "c.org protected", "c.org private", "c.org -"])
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
        sidebar.onDelete("a.org", nil)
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
