import AppKit
import Testing

@testable import Internote

@MainActor
struct NoteTabsControllerTests {
    let notes: NoteFolder
    let recovery: TemporaryFolder
    let library: NotesLibrary
    let tabs = NoteTabsController()

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
        self.library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        self.tabs.library = self.library
    }

    func write(_ path: String, _ source: String) async throws -> URL {
        let url = try self.notes.write(path, source)
        await self.library.scan()
        return url
    }

    var titles: [String] {
        return self.tabs.tabBar.tabs.map(\.titleLabel.stringValue)
    }

    /// Tabs that open later have it too, and the pane without tabs.
    @Test func everyTabIsOnThePaper() async throws {
        self.tabs.tone = .ivory
        self.tabs.loadViewIfNeeded()
        #expect(self.tabs.view.layer?.backgroundColor == PaperTone.ivory.page.cgColor)
        self.tabs.newTab()
        let editor = try #require(self.tabs.activeEditor)
        #expect(editor.textView.backgroundColor == PaperTone.ivory.page)
        #expect(editor.textView.enclosingScrollView?.backgroundColor == PaperTone.ivory.page)
        #expect(editor.header.tone == .ivory)
        self.tabs.tone = .gray
        #expect(editor.textView.enclosingScrollView?.backgroundColor == PaperTone.gray.page)
        self.tabs.tone = .white
        #expect(editor.textView.backgroundColor == .textBackgroundColor)
        #expect(self.tabs.view.layer?.backgroundColor == nil)
        await self.tabs.closeAll()
    }

    @Test func withoutTabsThePaneIsEmpty() {
        self.tabs.loadViewIfNeeded()
        #expect(self.tabs.view.subviews.isEmpty == true)
        #expect(self.tabs.editors.isEmpty == true)
        #expect(self.tabs.activeEditor == nil)
        #expect(self.tabs.tabBar.isHidden == true)
        #expect(self.tabs.closeActiveTab() == nil)
        self.tabs.activate(offset: 1)
        #expect(self.tabs.activeIndex == nil)
    }

    @Test func notesOpenInTheActiveTabOrANewOne() async throws {
        let first = try await self.write("a.org", "#+TITLE: Erste\n\nText\n")
        let second = try await self.write("b.org", "Ohne Titel\n")
        let third = try await self.write("c.org", "Dritte\n")
        var changes = 0
        self.tabs.onChange = { changes += 1 }
        await self.tabs.open(first).value
        #expect(self.tabs.editors.count == 1)
        #expect(self.tabs.activeEditor?.url == first)
        await self.tabs.open(second, inNewTab: true).value
        #expect(self.tabs.editors.count == 2)
        #expect(self.tabs.activeIndex == 1)
        #expect(self.titles == ["Erste", "Ohne Titel"])
        // A new title shows in the tab at once.
        self.tabs.activeEditor?.titleView.onChange("Mit Titel")
        #expect(self.titles == ["Erste", "Mit Titel"])
        #expect(self.tabs.tabBar.tabs.map(\.isActive) == [false, true])
        // Without a new tab, the active tab shows the note instead.
        await self.tabs.open(third).value
        #expect(self.tabs.openURLs == [first, third])
        // A note that is open already activates its tab.
        await self.tabs.open(first, inNewTab: true).value
        #expect(self.tabs.editors.count == 2)
        #expect(self.tabs.activeIndex == 0)
        #expect(self.tabs.view.subviews.contains(self.tabs.editors[0].view) == true)
        #expect(self.tabs.view.subviews.contains(self.tabs.editors[1].view) == false)
        #expect(changes > 0)
        await self.tabs.closeAll()
        #expect(self.tabs.editors.isEmpty == true)
    }

    @Test func aDoubleClickGivesTheActiveTabItsNoteBackAndOpensANewOne() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.tabs.open(first).value
        // The first click shows the note in the active tab, the second asks for a new tab.
        await self.tabs.open(second).value
        await self.tabs.open(second, inNewTab: true).value
        #expect(self.tabs.openURLs == [first, second])
        #expect(self.tabs.activeIndex == 1)
        #expect(await waitUntil { self.tabs.editors[0].url == first })
        await self.tabs.closeAll()
    }

    @Test func aDoubleClickInAnEmptyTabKeepsTheNoteThere() async throws {
        let first = try await self.write("a.org", "Eins\n")
        self.tabs.newTab()
        await self.tabs.open(first).value
        await self.tabs.open(first, inNewTab: true).value
        #expect(self.tabs.editors.count == 1)
        #expect(self.tabs.activeEditor?.url == first)
        await self.tabs.closeAll()
    }

    @Test func aLaterRequestForANewTabLeavesTheActiveTabAlone() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        var now = ContinuousClock.now
        self.tabs.now = { now }
        await self.tabs.open(first).value
        await self.tabs.open(second).value
        now += .seconds(2)
        await self.tabs.open(second, inNewTab: true).value
        #expect(self.tabs.openURLs == [second])
        await self.tabs.closeAll()
    }

    @Test func restoringOpensEveryNoteAndActivatesOne() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.tabs.restore([first, second], active: first)
        #expect(self.tabs.openURLs == [first, second])
        #expect(self.tabs.activeIndex == 0)
        await self.tabs.closeAll()
        await self.tabs.restore([first], active: second)
        #expect(self.tabs.activeIndex == 0)
        await self.tabs.closeAll()
    }

    @Test func eachTabKeepsItsOwnEditor() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.tabs.open(first).value
        let editor = try #require(self.tabs.activeEditor)
        editor.textView.setSelectedRange(NSRange(location: 4, length: 0))
        editor.textView.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        await self.tabs.open(second, inNewTab: true).value
        self.tabs.tabBar.tabs[0].select(nil)
        #expect(self.tabs.activeEditor === editor)
        #expect(editor.textView.string == "Eins!\n")
        #expect(editor.noteUndoManager.canUndo == true)
        #expect(editor.textView.selectedRange() == NSRange(location: 5, length: 0))
        await self.tabs.closeAll()
        #expect(try self.notes.read("a.org").hasSuffix("Eins!\n") == true)
    }

    @Test func closingATabActivatesTheNextUntilNoneAreLeft() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        let third = try await self.write("c.org", "Drei\n")
        await self.tabs.open(first).value
        await self.tabs.open(second, inNewTab: true).value
        await self.tabs.open(third, inNewTab: true).value
        var activated: [URL?] = []
        self.tabs.onActivate = { activated.append($0) }
        await self.tabs.closeTab(at: 0).value
        #expect(self.tabs.activeIndex == 1)
        #expect(self.tabs.activeEditor?.url == third)
        self.tabs.activate(0)
        self.tabs.tabBar.tabs[0].close(nil)
        #expect(self.tabs.activeEditor?.requestedURL == third)
        await self.tabs.closeActiveTab()?.value
        #expect(self.tabs.editors.isEmpty == true)
        #expect(activated.last == .some(nil))
        #expect(activated.contains(second) == true)
        self.tabs.newTab()
        self.tabs.newTab()
        self.tabs.activate(offset: 1)
        #expect(self.tabs.activeIndex == 0)
        self.tabs.activate(offset: -1)
        #expect(self.tabs.activeIndex == 1)
        #expect(self.titles == ["New Tab", "New Tab"])
        await self.tabs.closeAll()
    }

    @Test func eventsReachEveryTabAndRemovedNotesCloseTheirTab() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.tabs.open(first).value
        await self.tabs.open(second, inNewTab: true).value
        _ = self.library.replace(0 ..< 0, with: "x", in: first)
        try self.notes.write("a.org", "Anders\n")
        await self.library.save(first)
        self.tabs.handle(.conflict(first))
        #expect(self.tabs.editors[0].banner.isHidden == false)
        _ = await self.library.resolveConflict(in: first, keepingEdits: false)
        self.tabs.handle(.conflict(first))
        #expect(self.tabs.editors[0].banner.isHidden == true)
        self.tabs.handle(.removed(second))
        #expect(self.tabs.editors.count == 1)
        #expect(self.tabs.activeEditor?.url == first)
        var settings = TypographySettings()
        settings.textSize = .extraLarge
        self.tabs.apply(settings)
        self.tabs.newTab()
        await self.tabs.open(first).value
        #expect(self.tabs.activeIndex == 0)
        let font = self.tabs.editors[0].textView.attributedString().attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(abs((font?.pointSize ?? 0) - 15 * 1.3) < 0.001)
        await self.tabs.closeAll()
    }

    @Test func everyTabGetsTheLibraryAndTheSourceSettings() {
        let tabs = NoteTabsController()
        tabs.newTab()
        tabs.library = self.library
        #expect(tabs.editors.first?.library === self.library)
        let settings = SourceSettings(fontFamily: "Menlo", textSize: .large)
        tabs.sourceSettings = settings
        #expect(tabs.editors.first?.sourceSettings == settings)
        tabs.newTab()
        #expect(tabs.editors.last?.sourceSettings == settings)
    }

    @Test func linksFromAnyTabReachTheOwner() {
        var opened: [String] = []
        self.tabs.onOpenLink = { destination, _, inNewTab in opened.append(destination + (inNewTab == true ? " new" : "")) }
        self.tabs.isCommandClick = { false }
        self.tabs.newTab()
        self.tabs.activeEditor?.onOpenLink("id:x")
        // With ⌘ held in a new tab.
        self.tabs.isCommandClick = { true }
        self.tabs.activeEditor?.onOpenLink("id:y")
        #expect(opened == ["id:x", "id:y new"])
        #expect(NoteTabsController(coder: NSCoder()) == nil)
        let tabs = NoteTabsController()
        tabs.onActivate(nil)
        tabs.onOpenLink("x", nil, false)
        tabs.onChange()
        tabs.onHistoryChange(false, false)
    }
}

@MainActor
struct NoteTabBarViewTests {
    @Test func tabsShowTheirTitlesAndReportClicksAndCloses() throws {
        let bar = NoteTabBarView()
        var selected: [Int] = []
        var closed: [Int] = []
        bar.onSelect = { selected.append($0) }
        bar.onClose = { closed.append($0) }
        bar.show(["Eins", "Zwei"], active: 1)
        #expect(bar.isHidden == false)
        #expect(bar.tabs.map(\.titleLabel.stringValue) == ["Eins", "Zwei"])
        #expect(bar.tabs.map(\.isActive) == [false, true])
        #expect(bar.tabs.allSatisfy { $0.closeButton.isHidden == true })
        let click = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1))
        bar.tabs[0].mouseDown(with: click)
        bar.tabs[1].closeButton.performClick(nil)
        #expect(selected == [0])
        #expect(closed == [1])
        bar.show([], active: nil)
        #expect(bar.tabs.isEmpty == true)
        #expect(bar.isHidden == true)
        bar.wantsLayer = true
        #expect(bar.wantsUpdateLayer == true)
        bar.updateLayer()
        #expect(bar.layer?.cornerRadius == NoteTabBarView.height / 2)
        #expect(NoteTabBarView(coder: NSCoder()) == nil)
        #expect(NoteTabView(coder: NSCoder()) == nil)
        #expect(NoteTabBadgeView(coder: NSCoder()) == nil)
        let defaults = NoteTabBarView()
        defaults.onSelect(0)
        defaults.onClose(0)
        let tab = NoteTabView(title: "x", isActive: false)
        tab.onSelect()
        tab.onClose()
    }

    @Test func tabsKeepTheirViewsWhenTheirContentChanges() {
        let bar = NoteTabBarView()
        bar.show(["Eins", "Zwei", "Drei"], active: 0)
        let views = bar.tabs
        bar.show(["Eins", "Zwei!", "Drei"], active: 1)
        #expect(bar.tabs == views)
        #expect(bar.tabs.map(\.titleLabel.stringValue) == ["Eins", "Zwei!", "Drei"])
        #expect(bar.tabs.map(\.toolTip) == ["Eins", "Zwei!", "Drei"])
        #expect(bar.tabs.map(\.isActive) == [false, true, false])
        bar.show(["Drei"], active: 0)
        #expect(bar.tabs == [views[0]])
        #expect(views[1].superview == nil)
        bar.show(["Drei", "Vier"], active: 1)
        #expect(bar.tabs.first === views[0])
        #expect(bar.tabs.count == 2)
    }

    @Test func assistiveAppsSeeTabsTheyCanChooseAndClose() throws {
        let bar = NoteTabBarView()
        var selected: [Int] = []
        var closed: [Int] = []
        bar.onSelect = { selected.append($0) }
        bar.onClose = { closed.append($0) }
        bar.show(["Eins", "Zwei"], active: 1)
        #expect(bar.isAccessibilityElement() == true)
        #expect(bar.accessibilityRole() == .tabGroup)
        #expect(bar.accessibilityLabel() == "Open Notes")
        #expect(bar.tabs.allSatisfy { $0.isAccessibilityElement() == true && $0.accessibilityRole() == .radioButton && $0.accessibilitySubrole() == .tabButtonSubrole } == true)
        #expect(bar.tabs.map { $0.accessibilityLabel() } == ["Eins", "Zwei"])
        #expect(bar.tabs.map { $0.accessibilityValue() as? Bool } == [false, true])
        #expect(bar.tabs[0].accessibilityPerformPress() == true)
        #expect(selected == [0])
        let action = try #require(bar.tabs[1].accessibilityCustomActions()?.first)
        #expect(action.name == "Close Tab")
        #expect(action.handler?() == true)
        #expect(closed == [1])
    }

    @Test func theActiveTabHasThePagesColor() {
        let bar = NoteTabBarView()
        bar.paper = PaperSettings(isWholeWindow: false, page: .ivory, titleBar: .gray)
        bar.show(["Eins"], active: 0)
        let tab = bar.tabs[0]
        #expect(tab.paper == bar.paper)
        tab.updateLayer()
        #expect(tab.layer?.backgroundColor == PaperTone.ivory.page.cgColor)
        #expect(tab.layer?.borderColor == PaperTone.gray.tabEdge.cgColor)
        bar.updateLayer()
        #expect(bar.layer?.backgroundColor == PaperTone.gray.tabTrack.cgColor)
        bar.paper = PaperSettings(page: .sepia)
        tab.updateLayer()
        #expect(tab.layer?.backgroundColor == PaperTone.sepia.page.cgColor)
    }

    @Test func tabsShowTheirCloseButtonAndAFillUnderThePointer() throws {
        let tab = NoteTabView(title: "Eins", isActive: false)
        #expect(tab.mouseDownCanMoveWindow == false)
        tab.wantsLayer = true
        #expect(tab.wantsUpdateLayer == true)
        tab.updateLayer()
        #expect(tab.layer?.shadowOpacity == 0)
        let resting = tab.layer?.backgroundColor
        let event = try #require(
            NSEvent.enterExitEvent(
                with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0,
                userData: nil))
        tab.mouseEntered(with: event)
        #expect(tab.closeButton.isHidden == false)
        tab.updateLayer()
        #expect(tab.layer?.backgroundColor != resting)
        tab.mouseExited(with: event)
        #expect(tab.closeButton.isHidden == true)
        let active = NoteTabView(title: "Zwei", isActive: true)
        active.wantsLayer = true
        active.updateLayer()
        active.frame = NSRect(x: 0, y: 0, width: 200, height: 29)
        active.layout()
        active.updateLayer()
        #expect(active.layer?.shadowOpacity == 0.07)
        #expect(active.layer?.cornerRadius == 14.5)
        #expect(active.layer?.borderWidth == 0.5)
        let badge = NoteTabBadgeView()
        badge.frame = NSRect(origin: .zero, size: NoteTabBadgeView.size)
        // At 2x like a Retina display, also where there is none: the rim is half a point wide.
        let size = NoteTabBadgeView.size
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB))
        rep.size = size
        badge.cacheDisplay(in: badge.bounds, to: rep)
        // The rim at the edge's middle, between Rex's #D0D0D0 and #DADADA, and the body inside it.
        var pixel = [Int](repeating: 0, count: 4)
        rep.getPixel(&pixel, atX: rep.pixelsWide / 2, y: 0)
        #expect((0xCF ... 0xDB).contains(pixel[0]) == true)
        rep.getPixel(&pixel, atX: 4, y: rep.pixelsHigh / 2)
        #expect(pixel[0] > 0xD8)
    }

    @Test func longTitlesFadeOutInsteadOfEndingInAnEllipsis() {
        let label = NoteTabTitleLabel(labelWithString: String(repeating: "Ein sehr langer Titel ", count: 10))
        label.setFrameSize(NSSize(width: 160, height: 18))
        #expect(label.layer?.mask is CAGradientLayer)
        label.setFrameSize(NSSize(width: 10_000, height: 18))
        #expect(label.layer?.mask == nil)
        label.setFrameSize(.zero)
        #expect(label.layer?.mask == nil)
    }
}
