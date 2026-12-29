import AppKit
import Testing

@testable import Internote

@MainActor
struct HelpWindowControllerTests {
    static let long = "#+TITLE: Lang\n\n[[file:index.org][Inhalt]]\n\n" + (1 ... 200).map { "Zeile \($0)\n\n" }.joined()

    let folder: TemporaryFolder
    let application = ActivationSpy()
    let help: HelpWindowController

    init() throws {
        self.folder = try TemporaryFolder()
        for (name, source) in [
            ("index", "#+TITLE: Inhalt\n\n* Kopf\n[[file:long.org][Lang]] und /kursiv/\n- [ ] Punkt\n"), ("long", Self.long), ("other", "#+TITLE: Andere\n\nText\n")
        ] {
            try Data(source.utf8).write(to: self.folder.url.appending(path: "\(name).org"))
        }
        self.help = HelpWindowController(manual: Manual(folder: self.folder.url), application: self.application)
    }

    /// Whether back and forward are possible, in the title bar and in the menu.
    var possible: [[Bool]] {
        let items = [#selector(HelpWindowController.goBack(_:)), #selector(HelpWindowController.goForward(_:))].map { NSMenuItem(title: "", action: $0, keyEquivalent: "") }
        return [[self.help.titleBar.backButton, self.help.titleBar.forwardButton].map(\.isEnabled), items.map(self.help.validateMenuItem)]
    }

    func click(_ link: String) {
        #expect(self.help.textView(self.help.textView, clickedOnLink: link, at: 0) == true)
    }

    @Test func theWindowOpensWithTheContents() throws {
        defer { self.help.window.orderOut(nil) }
        self.help.show()
        #expect(self.help.window.isVisible == true)
        #expect(self.application.activationCount == 1)
        #expect(self.help.page?.id == "index")
        #expect(self.help.header.titleView.title == "Inhalt")
        #expect(self.help.window.title == "Internote Help")
        #expect(self.help.titleBar.titleLabel.stringValue == "Internote Help")
        // Only to read, and without markup a search would find.
        #expect(self.help.textView.isEditable == false)
        #expect(self.help.header.titleView.textView.isEditable == false)
        #expect(self.help.textView.string.contains("long.org") == false)
        #expect(self.help.textView.string.hasPrefix("Kopf\nLang und kursiv\n") == true)
        // It comes back with the page it had.
        self.help.open("other")
        self.help.show()
        #expect(self.help.page?.id == "other")
        #expect(HelpTitleBarView(coder: NSCoder()) == nil)
    }

    @Test func linksLeadToPagesAndOutOfTheApp() {
        var opened: [URL] = []
        self.help.onOpenLink(URL(filePath: "/"))
        self.help.onOpenLink = { opened.append($0) }
        self.help.open("index")
        self.click("file:long.org")
        #expect(self.help.page?.id == "long")
        for link in ["file:missing.org", "file:../other.org", "file:/etc/hosts", "id:x", NoteStyler.checkboxLink] {
            self.click(link)
        }
        #expect(self.help.page?.id == "long")
        #expect(opened.isEmpty == true)
        self.click("https://orgmode.org")
        #expect(opened == [URL(string: "https://orgmode.org")])
    }

    @Test func backAndForwardGoThroughThePages() throws {
        self.help.window.layoutIfNeeded()
        self.help.goBack(nil)
        #expect(self.help.page == nil)
        self.help.open("index")
        #expect(self.possible == [[false, false], [false, false]])
        self.help.open("long")
        self.help.window.layoutIfNeeded()
        let line = (self.help.textView.string as NSString).range(of: "Zeile 100\n").location
        self.help.textView.scroll(to: ScrollPlace(line: line))
        self.help.titleBar.contentsButton.performClick(nil)
        #expect(self.help.page?.id == "index")
        // The page that shows is no step.
        self.help.showContents(nil)
        #expect(self.possible == [[true, false], [true, false]])
        self.help.titleBar.backButton.performClick(nil)
        #expect(self.help.page?.id == "long")
        #expect(self.help.textView.scrollPlace?.line == line)
        #expect(self.possible == [[true, true], [true, true]])
        self.help.titleBar.forwardButton.performClick(nil)
        #expect(self.help.page?.id == "index")
        #expect(self.help.textView.scrollPlace == nil)
        let other = NSMenuItem(title: "", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "")
        #expect(self.help.validateMenuItem(other) == true)
    }

    @Test func aPageFollowsTheSettings() throws {
        var settings = TypographySettings()
        settings.textSize = .extraLarge
        self.help.apply(settings)
        #expect(self.help.page == nil)
        self.help.open("long")
        self.help.window.layoutIfNeeded()
        let line = (self.help.textView.string as NSString).range(of: "Zeile 100\n").location
        self.help.textView.scroll(to: ScrollPlace(line: line))
        self.help.apply(.standard)
        #expect((self.help.textView.textStorage?.attribute(.font, at: line, effectiveRange: nil) as? NSFont)?.pointSize == 15)
        #expect(self.help.textView.scrollPlace?.line == line)
        self.help.apply(PaperSettings(isWholeWindow: false, page: .ivory, titleBar: .gray))
        #expect(self.help.textView.backgroundColor == PaperTone.ivory.page)
        #expect(self.help.header.tone == .ivory)
        #expect(self.help.titleBar.tone == .gray)
    }

    /// Also when the lines are longer than the window is wide, so nothing ever moves the text.
    @Test(arguments: [LineLength.narrow, .normal, .wide, .full])
    func theTitleStartsWhereTheTextDoes(length: LineLength) throws {
        var settings = TypographySettings()
        settings.lineLength = length
        let help = HelpWindowController(manual: Manual(folder: self.folder.url), application: self.application, settings: settings)
        help.open("index")
        for width in [HelpWindowController.minimumSize.width, 760, 1_400] {
            help.window.setContentSize(NSSize(width: width, height: 500))
            help.window.layoutIfNeeded()
            let start = help.textView.textContainerOrigin.x + (help.textView.textContainer?.lineFragmentPadding ?? 0)
            #expect(start >= 24)
            // Views are placed on whole pixels.
            #expect(abs(help.header.titleView.textView.frame.minX - start) <= 0.5)
        }
    }

    @Test func findSearchesThePage() {
        self.help.open("long")
        self.help.window.layoutIfNeeded()
        #expect(self.help.textView.enclosingScrollView?.isFindBarVisible == false)
        self.help.find()
        #expect(self.help.textView.enclosingScrollView?.isFindBarVisible == true)
        #expect(self.help.isInFront() == false)
    }

    @Test func theWindowKeepsItsFrame() {
        var frames: [String] = []
        let help = self.help
        help.onFrameChange("")
        help.onFrameChange = { frames.append($0) }
        help.restoreFrame(help.window.frameDescriptor)
        help.window.setFrame(NSRect(x: 60, y: 60, width: 700, height: 500), display: false)
        let notification = Notification(name: NSWindow.didResizeNotification)
        help.windowDidMove(notification)
        help.windowDidResize(notification)
        help.windowDidBecomeKey(notification)
        help.windowDidResignKey(notification)
        help.windowDidExitFullScreen(notification)
        #expect(frames.last == help.window.frameDescriptor)
        #expect(help.window.contentMinSize == HelpWindowController.minimumSize)
    }
}
