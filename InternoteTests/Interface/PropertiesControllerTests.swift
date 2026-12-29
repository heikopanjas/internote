import AppKit
import Testing

@testable import Internote

@MainActor
struct PropertiesControllerTests {
    static let sharingItems = NoteSharing.menuItems(target: nil, action: #selector(MainWindowController.setSharing(_:))).filter { $0.isSeparatorItem == false }

    static let home = ShownMention(mention: Mention(kind: .context, name: "Home"), isRemovable: true)

    let controller = PropertiesController()
    let window: NSWindow
    let button = NSView(frame: NSRect(x: 100, y: 460, width: 28, height: 28))

    init() throws {
        self.window = NSWindow(contentRect: NSRect(x: 50, y: 100, width: 700, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        self.window.isReleasedWhenClosed = false
        self.window.orderFront(nil)
        try #require(self.window.contentView).addSubview(self.button)
    }

    func note(
        _ url: URL, sharing: NoteSharing? = nil, mentions: [ShownMention] = [], isEditable: Bool = true, created: Date? = nil, text: String = "Milch und Brot"
    )
        -> NoteProperties
    {
        return NoteProperties(
            file: NoteProperties.File(url: url, path: url.lastPathComponent), sharing: sharing, mentions: mentions, isEditable: isEditable, created: created, text: text)
    }

    func text(_ date: Date) -> String {
        return date.formatted(date: .long, time: .shortened)
    }

    func show() async -> Void {
        self.controller.show(over: self.window, under: self.button)
        await self.controller.loadTask?.value
    }

    func finish() -> Void {
        self.controller.close()
        self.window.orderOut(nil)
    }

    @Test func aNoteShowsAllItsProperties() async throws {
        let folder = try NoteFolder()
        let url = try folder.write("a.org", "Milch und Brot\n")
        let dates = try #require(await NoteFiles.dates(of: url))
        self.controller.properties = { self.note(url, sharing: .private, created: TestEnvironment.now) }
        await self.show()
        #expect(self.controller.isShown == true)
        #expect(self.controller.sharingButton.titleOfSelectedItem == "Private")
        #expect(self.controller.sharingButton.isEnabled == true)
        #expect(self.controller.createdLabel.stringValue == self.text(TestEnvironment.now))
        #expect(self.controller.modifiedLabel.stringValue == self.text(dates.modified))
        #expect(self.controller.pathLabel.stringValue == "a.org")
        #expect(self.controller.sizeLabel.stringValue == "3 words, 14 characters")
        #expect(self.controller.emptyLabel.isHidden == true)
        // Without a date of its own, the file's counts.
        self.controller.properties = { self.note(url, text: "a") }
        self.controller.reload()
        await self.controller.loadTask?.value
        #expect(self.controller.createdLabel.stringValue == self.text(dates.created))
        #expect(self.controller.sizeLabel.stringValue == "1 word, 1 character")
        #expect(self.controller.sharingButton.titleOfSelectedItem == "Use Default (Protected)")
        self.finish()
    }

    /// Everything has its place in the panel, and the panel no more height than that.
    @Test func thePanelIsAsHighAsWhatItShows() async throws {
        let url = URL(filePath: "/nowhere/\(String(repeating: "sehr-lang-", count: 20)).org")
        self.controller.properties = { self.note(url) }
        await self.show()
        let views = [self.controller.sharingButton, self.controller.createdLabel, self.controller.pathLabel, self.controller.revealButton, self.controller.sizeLabel]
        let content = self.controller.panel.content
        content.window?.layoutIfNeeded()
        #expect(self.controller.panel.frame.width == PropertiesController.width)
        #expect(content.frame.height == self.controller.panel.contentHeight)
        for view in views {
            #expect(content.bounds.contains(view.convert(view.bounds, to: content)) == true)
        }
        #expect(self.controller.pathLabel.toolTip == url.lastPathComponent)
        // The button is right after the file, which is cut to make room for it.
        let path = self.controller.pathLabel.convert(self.controller.pathLabel.bounds, to: content)
        let button = self.controller.revealButton.convert(self.controller.revealButton.bounds, to: content)
        #expect(path.width < self.controller.pathLabel.intrinsicContentSize.width)
        #expect(button.minX > path.maxX)
        #expect(button.minX - path.maxX < 16)
        #expect(abs(button.midY - path.midY) <= 1)
        let name = try #require(content.subviews(of: NSTextField.self).first { $0.stringValue == "File:" })
        #expect(abs(name.convert(name.bounds, to: content).midY - path.midY) <= 0.5)
        // The file is gone, so nothing is known about it.
        #expect(self.controller.modifiedLabel.stringValue == "–")
        let height = self.controller.panel.contentHeight
        let start = self.controller.sizeLabel.convert(self.controller.sizeLabel.bounds, to: content).minX
        self.controller.properties = { NoteProperties(file: nil, sharing: nil, mentions: [], isEditable: true, created: nil, text: "Milch") }
        self.controller.reload()
        await self.controller.loadTask?.value
        #expect(self.controller.panel.contentHeight < height)
        content.window?.layoutIfNeeded()
        #expect(self.controller.sizeLabel.convert(self.controller.sizeLabel.bounds, to: content).minX == start)
        #expect(self.controller.createdLabel.isHiddenOrHasHiddenAncestor == true)
        #expect(self.controller.pathLabel.isHiddenOrHasHiddenAncestor == true)
        #expect(self.controller.revealButton.isHiddenOrHasHiddenAncestor == true)
        #expect(self.controller.sizeLabel.isHiddenOrHasHiddenAncestor == false)
        #expect(self.controller.sizeLabel.stringValue == "1 word, 5 characters")
        self.controller.reveal(nil)
        self.finish()
    }

    /// The font of the settings, as it is when the popup opens; everything still fits.
    @Test(arguments: [(11, .small), (13, .regular), (15, .large)] as [(CGFloat, NSControl.ControlSize)])
    func everythingHasTheFont(size: CGFloat, controlSize: NSControl.ControlSize) async {
        self.controller.font = { NSFont.systemFont(ofSize: size) }
        self.controller.propertiesDisplay[.mentions] = .popup
        self.controller.properties = { self.note(URL(filePath: "/nowhere/20261227T161432-features.org"), mentions: [Self.home]) }
        await self.show()
        let content = self.controller.panel.content
        content.window?.layoutIfNeeded()
        // Buttons have text fields of their own inside.
        let labels = content.subviews(of: NSTextField.self).filter { ($0.superview is NSButton) == false }
        #expect(labels.count == 12)
        #expect(labels.allSatisfy { $0.font?.pointSize == size } == true)
        for button in [self.controller.sharingButton, self.controller.revealButton] {
            #expect(button.font?.pointSize == size)
            #expect(button.controlSize == controlSize)
        }
        #expect(content.bounds.contains(self.controller.sizeLabel.convert(self.controller.sizeLabel.bounds, to: content)) == true)
        self.finish()
    }

    /// Without its first row the popup is lower and starts at the same place. The menu still changes the sharing.
    @Test func theSharingCanBeLeftOut() async {
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org"), sharing: .public) }
        await self.show()
        let content = self.controller.panel.content
        let height = self.controller.panel.contentHeight
        let top = { (view: NSView) in
            content.window?.layoutIfNeeded()
            return content.bounds.maxY - view.convert(view.bounds, to: content).maxY
        }
        self.controller.propertiesDisplay = PropertiesDisplay(standardSharing: .private, places: [.sharing: .header])
        self.controller.reload()
        #expect(self.controller.sharingButton.isHiddenOrHasHiddenAncestor == true)
        #expect(self.controller.panel.contentHeight < height)
        #expect(abs(top(self.controller.createdLabel) - 28) <= 1)
        #expect(Self.sharingItems.allSatisfy(self.controller.panel.validateMenuItem) == true)
        self.controller.propertiesDisplay[.sharing] = .popup
        self.controller.reload()
        #expect(self.controller.sharingButton.isHiddenOrHasHiddenAncestor == false)
        #expect(self.controller.sharingButton.standard == .private)
        #expect(self.controller.panel.contentHeight == height)
        self.finish()
    }

    /// Each property has its rows, and the popup is only as high as those that are left.
    @Test(arguments: NoteProperty.allCases)
    func everyPropertyCanBeLeftOut(property: NoteProperty) async {
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org"), mentions: [Self.home]) }
        self.controller.propertiesDisplay[.mentions] = .both
        await self.show()
        let views: [(NoteProperty, NSView)] = [
            (.sharing, self.controller.sharingButton), (.mentions, self.controller.mentionBar), (.created, self.controller.createdLabel),
            (.modified, self.controller.modifiedLabel), (.file, self.controller.pathLabel), (.file, self.controller.revealButton), (.size, self.controller.sizeLabel)
        ]
        #expect(views.contains { $0.1.isHiddenOrHasHiddenAncestor } == false)
        let height = self.controller.panel.contentHeight
        self.controller.propertiesDisplay[property] = .header
        self.controller.reload()
        #expect(views.allSatisfy { $0.1.isHiddenOrHasHiddenAncestor == ($0.0 == property) } == true)
        #expect(self.controller.panel.contentHeight < height)
        self.finish()
    }

    @Test func withEverythingInTheHeaderThePopupSaysSo() async {
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org")) }
        for property in NoteProperty.allCases {
            self.controller.propertiesDisplay[property] = .header
        }
        await self.show()
        #expect(self.controller.emptyLabel.isHiddenOrHasHiddenAncestor == false)
        #expect(self.controller.emptyLabel.stringValue == "The properties show in the note header.")
        #expect(self.controller.sizeLabel.isHiddenOrHasHiddenAncestor == true)
        self.finish()
    }

    /// Many of them take several rows, for which the panel gets higher at once.
    @Test func contextsAndTagsShowIfChosen() async throws {
        var mentions = [Self.home] + MentionBarViewTests.tags(12)
        var isEditable = true
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org"), mentions: mentions, isEditable: isEditable) }
        await self.show()
        let bar = self.controller.mentionBar
        let height = self.controller.panel.contentHeight
        #expect(bar.isHiddenOrHasHiddenAncestor == true)
        self.controller.propertiesDisplay[.mentions] = .both
        self.controller.reload()
        let content = self.controller.panel.content
        content.window?.layoutIfNeeded()
        #expect(bar.isHiddenOrHasHiddenAncestor == false)
        #expect(bar.chips.count == 13)
        #expect(Set(bar.chips.map(\.frame.minY)).count > 1)
        #expect(self.controller.panel.contentHeight > height + 2 * ChipView.height(pointSize: 13))
        #expect(bar.frame.height == bar.intrinsicContentSize.height)
        #expect(bar.chips.allSatisfy { bar.bounds.contains($0.frame) } == true)
        #expect(content.bounds.contains(bar.convert(bar.bounds, to: content)) == true)
        #expect(content.bounds.contains(self.controller.sizeLabel.convert(self.controller.sizeLabel.bounds, to: content)) == true)
        // Taking one out, which the note may refuse.
        try #require(bar.chips.first).removeButton.performClick(nil)
        #expect(bar.chips.count == 13)
        self.controller.onRemoveMention = { mention in mentions.removeAll { $0.mention == mention } }
        try #require(bar.chips.first).removeButton.performClick(nil)
        #expect(bar.chips.count == 12)
        #expect(bar.mentions.contains(Self.home) == false)
        isEditable = false
        self.controller.reload()
        #expect(bar.chips.allSatisfy { $0.removeButton.isHidden } == true)
        mentions = []
        self.controller.reload()
        #expect(bar.isHiddenOrHasHiddenAncestor == true)
        #expect(self.controller.panel.contentHeight == height)
        self.finish()
    }

    @Test func withoutANoteItSaysSo() async {
        self.controller.propertiesDisplay[.mentions] = .popup
        await self.show()
        #expect(self.controller.emptyLabel.isHidden == false)
        #expect(self.controller.emptyLabel.stringValue == "No Note Selected")
        #expect(self.controller.sharingButton.isHiddenOrHasHiddenAncestor == true)
        #expect(self.controller.panel.canSetSharing == false)
        #expect(self.controller.mentionBar.mentions.isEmpty == true)
        self.finish()
    }

    /// The first note's file and size are asked for before the second's.
    @Test func onlyTheLatestNoteShows() async throws {
        let folder = try NoteFolder()
        let first = try folder.write("a.org", "a")
        let second = try folder.write("b.org", "b")
        self.controller.properties = { self.note(first, text: String(repeating: "Milch ", count: 20_000)) }
        self.controller.show(over: self.window, under: self.button)
        let earlier = self.controller.loadTask
        self.controller.properties = { self.note(second, text: "Brot") }
        self.controller.reload()
        // Nothing of the note before stays while its own values load.
        #expect(self.controller.sizeLabel.stringValue == "–")
        await self.controller.loadTask?.value
        await earlier?.value
        #expect(self.controller.pathLabel.stringValue == "b.org")
        #expect(self.controller.sizeLabel.stringValue == "1 word, 4 characters")
        self.finish()
    }

    @Test func aChoiceGoesToTheNoteAndShowsWhatItHasThen() async throws {
        self.controller.onSetSharing(nil)
        self.controller.onReveal(URL(filePath: "/"))
        var sharing: NoteSharing? = .public
        var accepts = true
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org"), sharing: sharing) }
        self.controller.onSetSharing = { sharing = accepts == true ? $0 : sharing }
        await self.show()
        self.controller.sharingButton.onChoose(.private)
        #expect(self.controller.sharingButton.own == .private)
        #expect(self.controller.panel.sharing == .private)
        accepts = false
        self.controller.panel.setSharing(Self.sharingItems[0])
        #expect(sharing == .private)
        #expect(self.controller.sharingButton.own == .private)
        self.finish()
    }

    @Test func theFileShowsInTheFinder() async throws {
        let url = URL(filePath: "/nowhere/a.org")
        var revealed: [URL] = []
        self.controller.onReveal = { revealed.append($0) }
        self.controller.properties = { self.note(url) }
        await self.show()
        let button = self.controller.revealButton
        #expect(button.title == "Show in Finder")
        NSApplication.shared.sendAction(try #require(button.action), to: button.target, from: button)
        #expect(revealed == [url])
        self.finish()
    }

    /// The menu's commands for a note are answered by the popup, or they would go on to the main window's.
    @Test func theMenuWorksOnThePopupsNote() async throws {
        let panel = self.controller.panel
        #expect(Self.sharingItems.contains(where: panel.validateMenuItem) == false)
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org"), sharing: .protected) }
        await self.show()
        #expect(Self.sharingItems.allSatisfy(panel.validateMenuItem) == true)
        #expect(Self.sharingItems.map(\.state) == [.off, .on, .off, .off])
        self.controller.properties = { self.note(URL(filePath: "/nowhere/a.org"), sharing: .protected, isEditable: false) }
        self.controller.reload()
        #expect(self.controller.sharingButton.isEnabled == false)
        #expect(Self.sharingItems.contains(where: panel.validateMenuItem) == false)
        #expect(Self.sharingItems.map(\.state) == [.off, .off, .off, .off])
        let source = NSMenuItem(title: "Show Source", action: #selector(MainWindowController.toggleSource(_:)), keyEquivalent: ".")
        #expect(panel.responds(to: source.action) == true)
        #expect(panel.validateMenuItem(source) == false)
        panel.toggleSource(source)
        for action in [#selector(MainWindowController.printNote(_:)), #selector(MainWindowController.exportNote(_:))] {
            #expect(panel.responds(to: action) == true)
            #expect(panel.validateMenuItem(NSMenuItem(title: "", action: action, keyEquivalent: "")) == false)
        }
        panel.printNote(nil)
        panel.exportNote(nil)
        let properties = NSMenuItem(title: "Properties…", action: #selector(MainWindowController.toggleProperties(_:)), keyEquivalent: "p")
        #expect(panel.responds(to: properties.action) == true)
        #expect(panel.validateMenuItem(properties) == true)
        panel.toggleProperties(properties)
        #expect(self.controller.isShown == false)
        self.finish()
    }

    @Test func itReportsOpeningAndClosingAndLoadsOnlyWhileItShows() async {
        self.controller.onVisibilityChange(true)
        var changes: [Bool] = []
        var loads = 0
        self.controller.onVisibilityChange = { changes.append($0) }
        self.controller.properties = {
            loads += 1
            return nil
        }
        self.controller.reload()
        self.controller.close()
        #expect(loads == 0)
        await self.show()
        self.controller.panel.cancelOperation(nil)
        #expect(changes == [true, false])
        #expect(loads == 1)
        self.finish()
    }

    /// Over a panel that floats above other apps, a click may not activate this one.
    @Test func aFloatingPopupLeavesTheOtherAppActive() {
        let floating = PropertiesController(isFloating: true).panel
        #expect(floating.styleMask.contains(.nonactivatingPanel) == true)
        #expect(floating.level == .floating)
        #expect(floating.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary]) == true)
        #expect(floating.hidesOnDeactivate == false)
        #expect(self.controller.panel.styleMask.contains(.nonactivatingPanel) == false)
        #expect(self.controller.panel.level == .normal)
        self.finish()
    }
}
