import AppKit
import IntertextHost
import Testing

@testable import Internote

@MainActor
struct MainWindowControllerTests {
    let folder: TemporaryFolder

    init() throws {
        self.folder = try TemporaryFolder()
    }

    func store() async throws -> NoteIndexStore {
        let store = try NoteIndexStore(url: self.folder.url.appending(path: "index.sqlite"))
        try await store.upsert(NoteIndexStoreTests.shopping)
        try await store.upsert(NoteIndexStoreTests.meeting)
        try await store.upsert(NoteIndexStoreTests.idea)
        return store
    }

    func make() -> MainWindowController {
        return MainWindowController(reloadDelay: .milliseconds(1))
    }

    func children(_ controller: MainWindowController, _ filter: NoteFilter) -> [SidebarNode] {
        return controller.sidebar.nodes.flatMap(\.subtree).first { $0.key == "entry:\(filter)" }?.children ?? []
    }

    @Test func windowStartsHiddenWithTwoPanesUnderItsOwnTitleBar() throws {
        let controller = self.make()
        #expect(controller.window.isVisible == false)
        #expect(controller.window.title == "Internote")
        #expect(controller.window.contentMinSize == MainWindowController.minimumSize)
        #expect(controller.window.styleMask.contains(.fullSizeContentView) == true)
        #expect(controller.window.toolbar == nil)
        #expect(controller.window.titleVisibility == .hidden)
        #expect(controller.window.titlebarAppearsTransparent == true)
        #expect(controller.split.splitViewItems.map(\.viewController) == [controller.sidebar, controller.tabs])
        #expect(controller.split.splitViewItems.first?.behavior == .sidebar)
        #expect(controller.split.splitViewItems.first?.allowsFullHeightLayout == false)
        controller.window.contentView?.layoutSubtreeIfNeeded()
        let content = try #require(controller.window.contentView)
        #expect(controller.titleBar.frame.maxY == content.bounds.maxY)
        #expect(controller.titleBar.frame.height == TitleBarView.height + TitleBarView.separatorHeight)
        #expect(controller.split.view.frame.maxY == controller.titleBar.frame.minY)
    }

    @Test func theTitleBarHoldsTheSidebarSymbolAndTheTabsAndTheSidebarHasSearch() throws {
        let controller = self.make()
        #expect(controller.titleBar.tabBar === controller.tabs.tabBar)
        #expect(controller.titleBar.sidebarButton.action == #selector(MainWindowController.showOrHideSidebar(_:)))
        #expect(controller.titleBar.sidebarButton.target === controller)
        #expect(controller.titleBar.sidebarButton.isBordered == false)
        #expect(controller.titleBar.propertiesButton.target === controller)
        #expect(controller.titleBar.queryButton.target === controller)
        #expect(controller.titleBar.aiQueryButton.target === controller)
        controller.window.contentView?.layoutSubtreeIfNeeded()
        let bar = controller.titleBar
        // A symbol's own margins move its button by a fraction of a point.
        let buttons = [bar.sidebarButton, bar.propertiesButton, bar.queryButton, bar.aiQueryButton, bar.backButton, bar.forwardButton]
        for (button, center) in zip(buttons, [101, 131, 161, 191, 221, 251]) {
            #expect(abs(button.frame.midX - CGFloat(center)) <= 0.5)
        }
        #expect(buttons.allSatisfy { $0.image != nil && $0.accessibilityLabel() == $0.toolTip } == true)
        #expect(bar.tabBar.frame.minX == 276)
        #expect(TitleBarView(coder: NSCoder()) == nil)
        #expect(controller.sidebar.searchField.delegate === controller)
        #expect(controller.sidebar.searchField.superview === controller.sidebar.view)
        #expect((controller.sidebar.view as? NSVisualEffectView)?.material == .sidebar)
    }

    @Test func clicksOnATabsCloseButtonReachTheButton() throws {
        let controller = self.make()
        controller.show()
        defer { controller.window.orderOut(nil) }
        controller.tabs.newTab()
        controller.tabs.newTab()
        controller.window.contentView?.layoutSubtreeIfNeeded()
        let tab = controller.tabs.tabBar.tabs[0]
        let entered = try #require(
            NSEvent.enterExitEvent(
                with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0,
                userData: nil))
        tab.mouseEntered(with: entered)
        controller.window.contentView?.layoutSubtreeIfNeeded()
        // The tabs sit partly under the system's transparent title bar; clicks still reach their controls.
        let frame = try #require(controller.window.contentView?.superview)
        let button = tab.closeButton
        #expect(frame.hitTest(button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)) === button)
        let title = tab.titleLabel
        #expect(frame.hitTest(title.convert(NSPoint(x: title.bounds.midX, y: title.bounds.midY), to: nil)) === title)
        button.performClick(nil)
        #expect(controller.tabs.editors.count == 1)
    }

    @Test func theWindowButtonsSitWhereRexHasThem() throws {
        let controller = self.make()
        controller.show()
        defer { controller.window.orderOut(nil) }
        for (index, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            let button = try #require(controller.window.standardWindowButton(kind))
            let container = try #require(button.superview)
            #expect(abs(button.frame.midX - (19.75 + CGFloat(index) * 20)) < 0.01)
            #expect(abs(container.bounds.height - button.frame.midY - 19.75) < 0.01)
        }
        for notification in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didExitFullScreenNotification] {
            controller.window.standardWindowButton(.closeButton)?.setFrameOrigin(.zero)
            switch notification {
                case NSWindow.didBecomeKeyNotification:
                    controller.windowDidBecomeKey(Notification(name: notification))
                case NSWindow.didResignKeyNotification:
                    controller.windowDidResignKey(Notification(name: notification))
                default:
                    controller.windowDidExitFullScreen(Notification(name: notification))
            }
            #expect(abs((controller.window.standardWindowButton(.closeButton)?.frame.midX ?? 0) - 19.75) < 0.01)
        }
    }

    @Test func withoutAnIndexTheWindowIsEmpty() async {
        let controller = self.make()
        await controller.reload()
        #expect(controller.sidebar.nodes.count == 1)
        #expect(self.children(controller, .all).isEmpty == true)
    }

    @Test func indexFillsTheSidebarTree() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reloadTask?.value
        #expect(controller.sidebar.nodes.map(\.children.count) == [2, 2, 3])
        #expect(self.children(controller, .all).map(\.notePath) == [NoteIndexStoreTests.shopping.path, NoteIndexStoreTests.meeting.path, NoteIndexStoreTests.idea.path])
        #expect(self.children(controller, .context("arbeit")).map(\.notePath) == [NoteIndexStoreTests.meeting.path])
    }

    @Test func searchNarrowsEveryEntry() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reloadTask?.value
        controller.sidebar.searchField.stringValue = "muller"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        await controller.reloadTask?.value
        #expect(controller.searchText == "muller")
        #expect(self.children(controller, .all).map(\.notePath) == [NoteIndexStoreTests.meeting.path])
        #expect(self.children(controller, .inbox).isEmpty == true)
    }

    @Test func anOlderReloadNeverReplacesANewerOne() async throws {
        let controller = self.make()
        // Many entries make the first reload slow; the second one, of another index, is quick.
        let slow = try NoteIndexStore(url: self.folder.url.appending(path: "slow.sqlite"))
        for number in 0 ..< 200 {
            try await slow.upsert(NoteRecord.testing(path: "\(number).org", tags: ["t\(number)a"]))
        }
        controller.store = slow
        let older = Task { await controller.reload() }
        await Task.yield()
        controller.store = try await self.store()
        await controller.reload()
        let shown = controller.sidebar.nodes.flatMap(\.subtree).compactMap(\.notePath)
        #expect(shown.contains(NoteIndexStoreTests.meeting.path) == true)
        await older.value
        #expect(controller.sidebar.nodes.flatMap(\.subtree).compactMap(\.notePath) == shown)
    }

    @Test func aReloadForAnEarlierSearchTextIsDropped() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reload()
        let everything = self.children(controller, .all).count
        controller.sidebar.searchField.stringValue = "muller"
        let older = Task { await controller.reload() }
        await Task.yield()
        controller.sidebar.searchField.stringValue = ""
        await older.value
        #expect(self.children(controller, .all).count == everything)
    }

    @Test func changesUntilTheReloadJoinIt() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        let first = controller.reloadTask
        controller.scheduleReload()
        #expect(controller.reloadTask == first)
        await first?.value
        #expect(controller.reloadTask == nil)
    }

    @Test func changingTheIndexTakesTheOldRowsAwayAtOnce() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reload()
        #expect(self.children(controller, .all).isEmpty == false)
        // A reload of the old index that is still running shows nothing anymore.
        let running = Task { await controller.reload() }
        await Task.yield()
        controller.store = nil
        #expect(self.children(controller, .all).isEmpty == true)
        await running.value
        #expect(self.children(controller, .all).isEmpty == true)
    }

    func failing() async throws -> (store: NoteIndexStore, failure: IndexFailure) {
        let failure = IndexFailure()
        let store = try NoteIndexStore(url: self.folder.url.appending(path: "failing.sqlite"), willUse: failure.check)
        for record in [NoteIndexStoreTests.shopping, NoteIndexStoreTests.meeting] {
            try await store.upsert(record)
        }
        return (store, failure)
    }

    /// An index that can't be read is not an empty one. What was there stays, with a word about it, until reading works again.
    @Test(arguments: [IndexFailure.busy, IndexFailure.unreadable, IndexFailure.corrupt])
    func aListThatCantBeReadKeepsItsNotes(error: SQLiteError) async throws {
        let (store, failure) = try await self.failing()
        let controller = self.make()
        controller.store = store
        await controller.reload()
        let shown = self.children(controller, .all).map(\.notePath)
        #expect(shown.count == 2)
        #expect(controller.sidebar.hasFailed == false)
        #expect(controller.sidebar.failureRow.isHidden == true)
        controller.sidebar.view.layoutSubtreeIfNeeded()
        let top = controller.sidebar.outlineView.enclosingScrollView?.frame.maxY ?? 0
        failure.set(error)
        await controller.reload()
        #expect(controller.sidebar.hasFailed == true)
        #expect(controller.sidebar.failureRow.isHidden == false)
        #expect(self.children(controller, .all).map(\.notePath) == shown)
        controller.sidebar.view.layoutSubtreeIfNeeded()
        #expect(controller.sidebar.outlineView.enclosingScrollView?.frame.maxY ?? 0 < top)
        failure.set(nil)
        controller.sidebar.retryButton.performClick(nil)
        await controller.reloadTask?.value
        #expect(controller.sidebar.hasFailed == false)
        #expect(controller.sidebar.failureRow.isHidden == true)
        // Another index has nothing to do with it.
        failure.set(error)
        await controller.reload()
        controller.store = try await self.store()
        #expect(controller.sidebar.hasFailed == false)
        await controller.reload()
        #expect(self.children(controller, .all).count == 3)
    }

    /// The rows of a fast typist's earlier texts are never loaded to the end, and what shows is about the last one.
    @Test func typingEndsWhatIsLoadingForTheTextBefore() async throws {
        let (store, failure) = try await self.failing()
        let controller = self.make()
        controller.store = store
        await controller.reloadTask?.value
        let uses = failure.uses
        for text in ["m", "mu", "mul", "mull", "mulle", "muller"] {
            controller.sidebar.searchField.stringValue = text
            controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        }
        await controller.reloadTask?.value
        #expect(self.children(controller, .all).map(\.notePath) == [NoteIndexStoreTests.meeting.path])
        // The counts and the list, once.
        #expect(failure.uses == uses + 2)
    }

    /// Changes that keep coming, as during a scan, don't end the load that is running, or the list would never change.
    @Test func changesWaitForTheLoadThatIsRunning() async throws {
        let (store, failure) = try await self.failing()
        let controller = self.make()
        controller.store = store
        await controller.reloadTask?.value
        let uses = failure.uses
        async let running: Void = controller.reload()
        await Task.yield()
        controller.scheduleReload()
        let scheduled = controller.reloadTask
        await running
        #expect(controller.sidebar.hasFailed == false)
        await scheduled?.value
        #expect(failure.uses == uses + 4)
    }

    @Test func closedIndexShowsNothing() async throws {
        let controller = self.make()
        let store = try await self.store()
        await store.close()
        controller.store = store
        await controller.reloadTask?.value
        #expect(self.children(controller, .all).isEmpty == true)
    }

    @Test func sidebarEventsReachTheOwner() {
        let controller = self.make()
        var deleted: [String] = []
        var selected: [String] = []
        controller.onDelete = { path, version in deleted.append("\(path) \(version != nil)") }
        var restored: [String] = []
        controller.onPutBack = { restored.append($0) }
        var newTabs: [String] = []
        controller.onOpenNote = { path, inNewTab in
            if inNewTab == true {
                newTabs.append(path)
            }
            else {
                selected.append(path)
            }
        }
        controller.sidebar.onDelete("a.org", DiskVersion("1"))
        controller.sidebar.onPutBack("b.org")
        #expect(restored == ["b.org"])
        controller.sidebar.onSelectNote("a.org")
        controller.sidebar.onOpenInNewTab("b.org")
        #expect(deleted == ["a.org true"])
        #expect(selected == ["a.org"])
        #expect(newTabs == ["b.org"])
    }

    @Test func searchFocusOpensTheWindowAndClosingIsReported() {
        let controller = self.make()
        var closed = 0
        controller.onClose = { closed += 1 }
        let split: NSSplitViewController? = controller.split
        split?.splitViewItems.first?.isCollapsed = true
        controller.focusSearch()
        #expect(controller.window.isVisible == true)
        #expect(split?.splitViewItems.first?.isCollapsed == false)
        #expect((controller.window.firstResponder as? NSView)?.isDescendant(of: controller.sidebar.searchField) == true)
        controller.window.performClose(nil)
        #expect(closed == 1)
    }

    @Test func notesAreFoundInTheSidebarByTheirPathInTheFolder() {
        let controller = self.make()
        #expect(controller.path(of: URL(filePath: "/notes/a.org")) == nil)
        controller.folder = URL(filePath: "/notes")
        #expect(controller.path(of: URL(filePath: "/notes/sub/a.org")) == "sub/a.org")
        #expect(controller.path(of: URL(filePath: "/elsewhere/a.org")) == nil)
        controller.folder = URL(filePath: "/notes/")
        #expect(controller.path(of: URL(filePath: "/notes/a.org")) == "a.org")
    }

    @Test func tabActionsReachTheTabs() {
        let controller = self.make()
        controller.newTab(nil)
        controller.newTab(nil)
        #expect(controller.tabs.editors.count == 2)
        #expect(controller.editor === controller.tabs.editors[1])
        controller.selectNextTab(nil)
        #expect(controller.tabs.activeIndex == 0)
        controller.selectPreviousTab(nil)
        #expect(controller.tabs.activeIndex == 1)
        controller.closeTab(nil)
        controller.closeTab(nil)
        #expect(controller.tabs.editors.isEmpty == true)
        var closed = 0
        controller.onClose = { closed += 1 }
        controller.show()
        controller.closeTab(nil)
        #expect(closed == 1)
    }

    @Test func theFrameIsReportedAndRestored() {
        let controller = self.make()
        var frames: [String] = []
        controller.onFrameChange = { frames.append($0) }
        controller.window.setFrame(NSRect(origin: NSScreen.testFrame.offsetBy(dx: 10, dy: 20).origin, size: NSSize(width: 800, height: 500)), display: false)
        let other = self.make()
        // Descriptors leave the toolbar out and add it back, so a round trip between main windows keeps the frame.
        other.restoreFrame(controller.window.frameDescriptor)
        #expect(other.window.frame == controller.window.frame)
        controller.windowDidMove(Notification(name: NSWindow.didMoveNotification))
        controller.windowDidResize(Notification(name: NSWindow.didResizeNotification))
        #expect(frames.count >= 2)
        #expect(frames.last == controller.window.frameDescriptor)
        let defaults = self.make()
        defaults.onFrameChange("x")
    }

    @Test func eachAreaHasItsPaper() {
        let controller = self.make()
        controller.paper = PaperSettings(isWholeWindow: false, page: .ivory, titleBar: .gray, sidebar: .sepia)
        #expect(controller.titleBar.paper == controller.paper)
        #expect(controller.titleBar.tabBar.paper == controller.paper)
        #expect(controller.sidebar.tone == .sepia)
        #expect(controller.tabs.tone == .ivory)
        let box = controller.sidebar.view.subviews(of: NSBox.self).first
        #expect(box?.isHidden == false)
        #expect(box?.fillColor == PaperTone.sepia.sidebar)
        #expect(controller.window.backgroundColor == PaperTone.sepia.sidebar)
        // White is the system's material.
        controller.paper = PaperSettings()
        #expect(box?.isHidden == true)
        #expect(controller.window.backgroundColor == .windowBackgroundColor)
    }

    @Test func theTitleBarIsDrawnInItsTone() throws {
        let bar = TitleBarView(tabBar: NoteTabBarView())
        bar.wantsLayer = true
        #expect(bar.wantsUpdateLayer == true)
        bar.updateLayer()
        #expect(bar.layer?.backgroundColor == PaperTone.white.titleBar.cgColor)
        bar.paper = PaperSettings(page: .sepia)
        bar.updateLayer()
        #expect(bar.layer?.backgroundColor == PaperTone.sepia.titleBar.cgColor)
        #expect(bar.mouseDownCanMoveWindow == false)
        let separator = TitleBarSeparatorView()
        separator.wantsLayer = true
        #expect(separator.wantsUpdateLayer == true)
        separator.updateLayer()
        #expect(separator.layer?.backgroundColor != nil)
    }

    @Test func dragsMoveTheWindowAndDoubleClicksFollowTheSystemSetting() throws {
        let controller = self.make()
        let bar = controller.titleBar
        var drags = 0
        bar.drag = { _ in drags += 1 }
        func click(_ count: Int) throws -> NSEvent {
            return try #require(
                NSEvent.mouseEvent(
                    with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: controller.window.windowNumber, context: nil,
                    eventNumber: 0, clickCount: count, pressure: 1))
        }
        bar.mouseDown(with: try click(1))
        #expect(drags == 1)
        bar.doubleClickAction = { "None" }
        let frame = controller.window.frame
        bar.mouseDown(with: try click(2))
        #expect(controller.window.frame == frame)
        #expect(drags == 1)
        bar.doubleClickAction = { "Maximize" }
        bar.mouseDown(with: try click(2))
        bar.doubleClickAction = { "Minimize" }
        bar.mouseDown(with: try click(2))
        let fresh = TitleBarView(tabBar: NoteTabBarView())
        _ = fresh.doubleClickAction()
        // Without a window the default drag does nothing.
        fresh.drag(try click(1))
    }

    @Test func theSidebarItemOpensAndClosesTheSidebarAndNamesWhatItDoes() async throws {
        let controller = self.make()
        let sidebarItem = try #require(controller.split.splitViewItems.first)
        let item = NSMenuItem(title: "Show Sidebar", action: #selector(MainWindowController.showOrHideSidebar(_:)), keyEquivalent: "b")
        #expect(controller.validateMenuItem(item) == true)
        #expect(item.title == "Hide Sidebar")
        controller.showOrHideSidebar(nil)
        #expect(await waitUntil { sidebarItem.isCollapsed == true } == true)
        #expect(controller.validateMenuItem(item) == true)
        #expect(item.title == "Show Sidebar")
        controller.showOrHideSidebar(nil)
        #expect(await waitUntil { sidebarItem.isCollapsed == false } == true)
    }

    @Test func theSidebarButtonIsFilledWhileTheSidebarShows() throws {
        let controller = self.make()
        let button = controller.titleBar.sidebarButton
        let sidebarItem = try #require(controller.split.splitViewItems.first)
        let filled = try #require(button.image?.tiffRepresentation)
        // As when its edge is dragged to the side.
        sidebarItem.isCollapsed = true
        #expect(controller.titleBar.sidebarButton.isFilled == false)
        #expect(button.image?.tiffRepresentation != filled)
        sidebarItem.isCollapsed = false
        #expect(controller.titleBar.sidebarButton.isFilled == true)
        #expect(button.image?.tiffRepresentation == filled)
    }

    @Test func theArrowsAndTheirMenuItemsFollowTheHistory() async throws {
        let notes = try NoteFolder()
        let recovery = try TemporaryFolder()
        let first = try notes.write("a.org", "Eins\n")
        let second = try notes.write("b.org", "Zwei\n")
        let library = NotesLibrary(folder: notes.url, configuration: .testing(recovery: recovery.url))
        await library.scan()
        let controller = self.make()
        controller.tabs.library = library
        let items = [#selector(MainWindowController.goBack(_:)), #selector(MainWindowController.goForward(_:))].map { NSMenuItem(title: "", action: $0, keyEquivalent: "") }
        /// Whether back and forward are possible, in the title bar and in the menu.
        func possible() -> [[Bool]] {
            return [[controller.titleBar.backButton, controller.titleBar.forwardButton].map(\.isEnabled), items.map(controller.validateMenuItem)]
        }
        #expect(possible() == [[false, false], [false, false]])
        await controller.tabs.open(first).value
        await controller.tabs.open(second).value
        #expect(possible() == [[true, false], [true, false]])
        controller.titleBar.backButton.performClick(nil)
        await controller.editor?.switchTask?.value
        #expect(controller.editor?.url == first)
        #expect(possible() == [[false, true], [false, true]])
        controller.titleBar.forwardButton.performClick(nil)
        await controller.editor?.switchTask?.value
        #expect(controller.editor?.url == second)
        await controller.tabs.closeAll()
    }

    func click(at time: TimeInterval) -> NSEvent? {
        return NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: time, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
    }

    @Test func theQueryPopupOpensAndClosesFromTheTitleBar() throws {
        let controller = self.make()
        defer { controller.window.orderOut(nil) }
        let button = controller.titleBar.queryButton
        let outlined = try #require(button.image?.tiffRepresentation)
        controller.popups.currentEvent = { self.click(at: 1) }
        controller.clickedQueryButton(nil)
        #expect(controller.query.isShown == true)
        #expect(controller.query.panel.parent === controller.window)
        // It hangs from the button, also after the window changed its size.
        for size in [NSSize(width: 900, height: 600), NSSize(width: 800, height: 500)] {
            controller.window.setContentSize(size)
            controller.window.layoutIfNeeded()
            controller.query.panel.place()
            #expect(controller.query.panel.frame.maxY == controller.window.convertToScreen(button.convert(button.bounds, to: nil)).minY.rounded(.up))
        }
        #expect(button.image?.tiffRepresentation != outlined)
        // The next click makes the window the key window, which closes the popup, and then reaches the button.
        controller.popups.currentEvent = { self.click(at: 2) }
        controller.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
        controller.clickedQueryButton(nil)
        #expect(controller.query.isShown == false)
        #expect(button.image?.tiffRepresentation == outlined)
        controller.popups.currentEvent = { self.click(at: 3) }
        controller.clickedQueryButton(nil)
        #expect(controller.query.isShown == true)
        controller.toggleQuery()
        #expect(controller.query.isShown == false)
        controller.popups.currentEvent = { nil }
        controller.toggleQuery()
        controller.windowWillClose(Notification(name: NSWindow.willCloseNotification))
        #expect(controller.query.isShown == false)
        _ = self.make().popups.currentEvent()
    }

    /// A click on the other button closes the popup that shows, and opens the button's own.
    @Test func onlyOnePopupShowsAtATime() throws {
        let controller = self.make()
        defer { controller.window.orderOut(nil) }
        let button = controller.titleBar.aiQueryButton
        let outlined = try #require(button.image?.tiffRepresentation)
        controller.popups.currentEvent = { self.click(at: 1) }
        controller.clickedQueryButton(nil)
        controller.popups.currentEvent = { self.click(at: 2) }
        controller.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
        controller.clickedAIQueryButton(nil)
        #expect(controller.query.isShown == false)
        #expect(controller.aiQuery.isShown == true)
        #expect(button.image?.tiffRepresentation != outlined)
        controller.toggleQuery()
        #expect(controller.query.isShown == true)
        #expect(controller.aiQuery.isShown == false)
        #expect(button.image?.tiffRepresentation == outlined)
        controller.toggleAIQuery()
        controller.toggleAIQuery()
        #expect(controller.query.isShown == false)
        #expect(controller.aiQuery.isShown == false)
    }

    @Test func theQueryPopupFollowsTheIndexAndOpensNotes() async throws {
        let controller = self.make()
        defer { controller.window.orderOut(nil) }
        controller.store = try await self.store()
        var opened: [String] = []
        controller.onOpenNote = { path, _ in opened.append(path) }
        controller.toggleQuery()
        controller.query.panel.editor.insertText("brandnew", replacementRange: NSRange(location: NSNotFound, length: 0))
        await controller.query.loadTask?.value
        #expect(controller.query.notes.isEmpty == true)
        try await controller.store?.upsert(NoteRecord.testing(path: "new.org", body: "brandnew"))
        await controller.reload()
        // The reload for the new index can come late and search once more.
        #expect(await waitUntil { controller.query.notes.map(\.path) == ["new.org"] } == true)
        controller.query.panel.onCommandReturn()
        await controller.query.openTask?.value
        #expect(opened == ["new.org"])
    }

    @Test func titleBarButtonsNeverTakeTheFocus() throws {
        let controller = self.make()
        controller.tabs.newTab()
        let bar = controller.titleBar
        #expect([bar.sidebarButton, bar.propertiesButton, bar.queryButton, bar.aiQueryButton].allSatisfy(\.refusesFirstResponder) == true)
        #expect(try #require(controller.tabs.tabBar.tabs.first).closeButton.refusesFirstResponder == true)
        #expect(controller.window.initialFirstResponder === controller.sidebar.outlineView)
    }

    @Test func aClosingSidebarGivesItsFocusToTheNote() async throws {
        let controller = self.make()
        let sidebarItem = try #require(controller.split.splitViewItems.first)
        controller.show()
        defer { controller.window.orderOut(nil) }
        controller.window.makeFirstResponder(controller.sidebar.outlineView)
        controller.showOrHideSidebar(nil)
        #expect(controller.window.firstResponder === controller.window)
        #expect(await waitUntil { sidebarItem.isCollapsed == true } == true)
        controller.showOrHideSidebar(nil)
        #expect(await waitUntil { sidebarItem.isCollapsed == false } == true)
        controller.tabs.newTab()
        controller.focusSearch()
        controller.showOrHideSidebar(nil)
        #expect(controller.window.firstResponder === controller.editor?.textView)
    }

    @Test func showSourceNeedsANoteAndNamesWhatItDoes() async throws {
        let controller = self.make()
        let item = NSMenuItem(title: "Show Source", action: #selector(MainWindowController.toggleSource(_:)), keyEquivalent: ".")
        #expect(controller.validateMenuItem(item) == false)
        #expect(controller.validateMenuItem(NSMenuItem(title: "Other", action: #selector(NSText.selectAll(_:)), keyEquivalent: "")) == true)
        controller.toggleSource(nil)
        let notes = try NoteFolder()
        let recovery = try TemporaryFolder()
        let library = NotesLibrary(folder: notes.url, configuration: .testing(recovery: recovery.url))
        let url = try notes.write("a.org", "#+TITLE: A\n\nText\n")
        await library.scan()
        controller.tabs.library = library
        await controller.tabs.open(url).value
        #expect(controller.validateMenuItem(item) == true)
        #expect(item.title == "Show Source")
        controller.toggleSource(nil)
        #expect(controller.editor?.isShowingSource == true)
        #expect(controller.validateMenuItem(item) == true)
        #expect(item.title == "Hide Source")
        await controller.tabs.closeAll()
    }

    @Test func theMenuChangesTheSharingOfTheActiveNote() async throws {
        let controller = self.make()
        let items = NoteSharing.menuItems(target: nil, action: #selector(MainWindowController.setSharing(_:))).filter { $0.isSeparatorItem == false }
        #expect(items.contains(where: controller.validateMenuItem) == false)
        #expect(items.map(\.state) == [.off, .off, .off, .off])
        controller.setSharing(items[0])
        let notes = try NoteFolder()
        let recovery = try TemporaryFolder()
        let library = NotesLibrary(folder: notes.url, configuration: .testing(recovery: recovery.url))
        let url = try notes.write("a.org", "#+TITLE: A\n\nText\n")
        await library.scan()
        controller.tabs.library = library
        await controller.tabs.open(url).value
        #expect(items.allSatisfy(controller.validateMenuItem) == true)
        #expect(items.map(\.state) == [.off, .off, .off, .on])
        controller.setSharing(items[2])
        #expect(items.allSatisfy(controller.validateMenuItem) == true)
        #expect(items.map(\.state) == [.off, .off, .on, .off])
        // Not behind a popup, which lists the note as it was, nor in the source.
        controller.toggleQuery()
        defer { controller.window.orderOut(nil) }
        #expect(controller.query.isShown == true)
        #expect(controller.validateMenuItem(items[0]) == false)
        controller.toggleQuery()
        #expect(controller.validateMenuItem(items[0]) == true)
        controller.toggleSource(nil)
        #expect(controller.validateMenuItem(items[0]) == false)
        await controller.tabs.closeAll()
        #expect(try notes.read("a.org").contains("#+INTERNOTE_SHARING: private\n") == true)
    }

    @Test func printAndExportNeedANote() async throws {
        let controller = self.make()
        controller.printNote(nil)
        controller.exportNote(nil)
        var calls: [String] = []
        controller.onPrint = { calls.append("print") }
        controller.onExport = { calls.append("export") }
        let items = [#selector(MainWindowController.printNote(_:)), #selector(MainWindowController.exportNote(_:))].map { NSMenuItem(title: "", action: $0, keyEquivalent: "") }
        #expect(items.contains(where: controller.validateMenuItem) == false)
        controller.tabs.newTab()
        #expect(items.contains(where: controller.validateMenuItem) == false)
        #expect(await controller.editor?.printedNote() == nil)
        let notes = try NoteFolder()
        let recovery = try TemporaryFolder()
        let library = NotesLibrary(folder: notes.url, configuration: .testing(recovery: recovery.url))
        let url = try notes.write("a.org", "Text\n")
        await library.scan()
        controller.tabs.library = library
        await controller.tabs.open(url).value
        #expect(items.allSatisfy(controller.validateMenuItem) == true)
        // From the source it is still the note.
        controller.toggleSource(nil)
        #expect(await controller.editor?.printedNote()?.body == "Text\n")
        controller.printNote(nil)
        controller.exportNote(nil)
        #expect(calls == ["print", "export"])
        await controller.tabs.closeAll()
    }

    @Test func theActiveNotesPropertiesOpenFromTheTitleBar() async throws {
        let controller = self.make()
        defer { controller.window.orderOut(nil) }
        let popup = controller.properties
        controller.popups.currentEvent = { self.click(at: 1) }
        controller.clickedPropertiesButton(nil)
        #expect(popup.isShown == true)
        #expect(controller.titleBar.propertiesButton.isFilled == true)
        #expect(popup.emptyLabel.isHidden == false)
        popup.sharingButton.onChoose(.public)
        // An empty tab has no note either.
        controller.tabs.newTab()
        popup.reload()
        #expect(popup.emptyLabel.isHidden == false)
        controller.popups.currentEvent = { self.click(at: 2) }
        controller.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
        controller.clickedPropertiesButton(nil)
        #expect(popup.isShown == false)
        #expect(controller.titleBar.propertiesButton.isFilled == false)
        let notes = try NoteFolder()
        let recovery = try TemporaryFolder()
        let library = NotesLibrary(folder: notes.url, configuration: .testing(recovery: recovery.url))
        let source = ":PROPERTIES:\n:ID:       x\n:CREATED:  [2026-12-20 Sun 15:27]\n:END:\n#+TITLE: A\n\nMilch und *Brot*\n"
        let url = try notes.write("tief/a.org", source)
        await library.scan()
        controller.tabs.library = library
        await controller.tabs.open(url).value
        controller.toggleProperties(nil)
        await popup.loadTask?.value
        #expect(popup.pathLabel.stringValue == "a.org")
        #expect(popup.createdLabel.stringValue == TestEnvironment.now.formatted(date: .long, time: .shortened))
        #expect(popup.sizeLabel.stringValue == "3 words, 14 characters")
        // Looking changes nothing.
        controller.toggleProperties(nil)
        #expect(popup.isShown == false)
        #expect(library.live.session.documents[url]?.text.string == source)
        controller.folder = notes.url
        controller.toggleProperties(nil)
        #expect(popup.pathLabel.stringValue == "tief/a.org")
        popup.sharingButton.onChoose(.private)
        #expect(popup.sharingButton.own == .private)
        #expect(library.live.session.documents[url]?.text.string.contains("#+INTERNOTE_SHARING: private\n") == true)
        controller.editor?.noteUndoManager.undo()
        #expect(library.live.session.documents[url]?.text.string == source)
        // Contexts and tags in the popup instead of the header, and taken out there.
        controller.tabs.propertiesDisplay[.mentions] = .popup
        popup.propertiesDisplay[.mentions] = .popup
        let kauf = Mention(kind: .tag, name: "kauf")
        controller.editor?.set(kauf, isOn: true)
        popup.reload()
        #expect(controller.editor?.mentionBar.isHidden == true)
        #expect(controller.editor?.header.mentions.map(\.mention) == [kauf])
        #expect(popup.mentionBar.mentions.map(\.mention) == [kauf])
        try #require(popup.mentionBar.chips.first).removeButton.performClick(nil)
        #expect(popup.mentionBar.mentions.isEmpty == true)
        #expect(library.live.session.documents[url]?.text.string == source)
        controller.editor?.noteUndoManager.undo()
        controller.editor?.noteUndoManager.undo()
        #expect(library.live.session.documents[url]?.text.string == source)
        controller.toggleQuery()
        #expect(popup.isShown == false)
        #expect(controller.query.isShown == true)
        // The source has the keyword itself.
        controller.toggleSource(nil)
        controller.toggleProperties(nil)
        #expect(popup.sharingButton.isEnabled == false)
        popup.onRemoveMention(kauf)
        controller.toggleProperties(nil)
        await controller.tabs.closeAll()
        #expect(try notes.read("tief/a.org") == source)
    }

    @Test func defaultCallbacksDoNothing() {
        let controller = self.make()
        controller.onClose()
        controller.onDelete("a", nil)
        controller.onPutBack("a")
        controller.onOpenNote("a", false)
    }
}
