import AppKit
import IntertextHost
import Security
import Testing

@testable import Internote

@MainActor
struct AppDelegateTests {
    static let note = ":PROPERTIES:\n:ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10\n:END:\n#+TITLE: Einkauf\n"

    let test: TestEnvironment
    static let launchNotification = Notification(name: NSApplication.didFinishLaunchingNotification)

    init() throws {
        self.test = try TestEnvironment()
    }

    func launch() -> AppDelegate {
        let delegate = AppDelegate(environment: self.test.environment)
        delegate.applicationDidFinishLaunching(Self.launchNotification)
        return delegate
    }

    /// The version of a note's file now, as a fresh row of the sidebar has it.
    func version(of path: String, in delegate: AppDelegate) -> DiskVersion {
        let url = delegate.library?.folder.appending(path: path)
        return url.flatMap { NoteFiles.read($0).content?.version } ?? DiskVersion("none")
    }

    /// Launches with a notes folder holding one note and waits until the library has indexed it.
    func launchWithNote() async throws -> (AppDelegate, URL) {
        let folder = try self.test.chooseNotesFolder()
        let url = folder.appending(path: "a.org")
        try Data(Self.note.utf8).write(to: url)
        let delegate = self.launch()
        await delegate.libraryTask?.value
        return (delegate, NoteFiles.canonical(folder).appending(path: "a.org"))
    }

    func close(_ delegate: AppDelegate) {
        delegate.welcomeWindow.window.orderOut(nil)
        delegate.mainWindow.onClose = {}
        delegate.mainWindow.window.close()
        delegate.settingsWindow.window.close()
    }

    func finish(_ delegate: AppDelegate) async {
        await delegate.mainWindow.tabs.closeAll()
        self.close(delegate)
        await delegate.libraryTask?.value
        await delegate.library?.shutDown()
        await delegate.indexer?.shutDown()
    }

    /// Types into the note through the running library.
    func edit(_ url: URL, in delegate: AppDelegate) async throws {
        let library = try #require(delegate.library)
        let view = try await library.openView(on: url)
        _ = try library.perform(.move(.documentEnd, extending: false), in: view)
        _ = try library.perform(.type("x"), in: view)
    }

    func saved(_ url: URL) -> Bool {
        return (try? String(contentsOf: url, encoding: .utf8)) == Self.note + "x"
    }

    /// The app hosting the tests runs without its delegate, so it never opens the user's notes folder.
    @Test func testHostRunsWithoutTheAppDelegate() {
        #expect(NSApplication.shared.delegate == nil)
    }

    /// The shortcut recorder stores the default shortcut in the standard preferences, which must not be the app's.
    @Test func testHostHasPreferencesOfItsOwn() {
        #expect(Bundle.main.bundleIdentifier == "com.panjas.internote.testhost")
    }

    @Test func firstStartShowsOnlyTheWelcomeWindow() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.welcomeWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.messageLabel.stringValue.contains("in a folder you choose") == true)
        #expect(delegate.mainWindow.window.isVisible == false)
        #expect(delegate.isStarted == false)
        #expect(delegate.library == nil)
        #expect(self.test.menuHost.mainMenu?.items.isEmpty == false)
    }

    @Test func unresolvableFolderShowsTheWelcomeWindowAgain() {
        self.test.preferences.notesFolderBookmark = Data("gone".utf8)
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.welcomeWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.messageLabel.stringValue.contains("cannot find your notes folder") == true)
        #expect(delegate.mainWindow.window.isVisible == false)
        #expect(delegate.isStarted == false)
    }

    @Test func chosenFolderOpensTheMainWindowAndIndexesTheNotes() async throws {
        let (delegate, _) = try await self.launchWithNote()
        #expect(delegate.mainWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.window.isVisible == false)
        #expect(delegate.isStarted == true)
        #expect(self.test.application.activationCount == 1)
        #expect(delegate.library?.noteCount == 1)
        #expect(try await delegate.indexer?.store.paths() == ["a.org"])
        #expect(delegate.mainWindow.store != nil)
        await self.finish(delegate)
    }

    /// The names of a moment ago are better than none, but only those of the same folder.
    @Test func namesStayWhenTheIndexCantBeRead() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data("#+FILETAGS: :kauf:\n".utf8).write(to: url)
        await delegate.library?.scan()
        await delegate.indexer?.flush()
        #expect(await delegate.mentionSuggestions().tags == ["kauf"])
        await delegate.indexer?.store.close()
        #expect(await delegate.mentionSuggestions().tags == ["kauf"])
        await self.finish(delegate)
        delegate.capture.panel.orderOut(nil)
        let other = self.launch()
        await other.libraryTask?.value
        await other.indexer?.store.close()
        #expect(await other.mentionSuggestions().tags.isEmpty == true)
        await self.finish(other)
    }

    @Test func appRunsWithoutAnIndexThatCannotBeOpened() async throws {
        let blocker = self.test.recovery.url.appending(path: "blocker")
        try Data().write(to: blocker)
        self.test.indexFile = blocker.appending(path: "index.sqlite")
        let (delegate, _) = try await self.launchWithNote()
        #expect(delegate.indexer == nil)
        #expect(delegate.library?.noteCount == 1)
        #expect(delegate.mainWindow.store == nil)
        await self.finish(delegate)
    }

    @Test func choosingAFolderInTheWelcomeWindowStartsTheApp() async throws {
        let delegate = self.launch()
        let folder = try self.test.folders.makeFolder("Notes")
        self.test.panel.choose(folder)
        delegate.welcomeWindow.chooseFolder(nil)
        #expect(delegate.isStarted == true)
        #expect(delegate.mainWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.window.isVisible == false)
        await delegate.libraryTask?.value
        #expect(delegate.library?.folder == NoteFiles.canonical(folder))
        await self.finish(delegate)
    }

    @Test func menuItemsStayDisabledUntilAFolderIsChosen() async throws {
        let item = NSMenuItem(title: "New Note", action: #selector(AppDelegate.newNote(_:)), keyEquivalent: "n")
        let waiting = self.launch()
        defer { self.close(waiting) }
        #expect(waiting.validateMenuItem(item) == false)
        let (started, _) = try await self.launchWithNote()
        #expect(started.validateMenuItem(item) == true)
        await self.finish(started)
    }

    @Test func checkingForUpdatesNeedsNoFolderAndFollowsSparkle() {
        let item = NSMenuItem(title: "Check for Updates…", action: #selector(AppDelegate.checkForUpdates(_:)), keyEquivalent: "")
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.validateMenuItem(item) == true)
        delegate.checkForUpdates(nil)
        #expect(self.test.updater.checkCount == 1)
        self.test.updater.canCheckForUpdates = false
        #expect(delegate.validateMenuItem(item) == false)
    }

    @Test func reopeningBeforeAFolderIsChosenShowsTheWelcomeWindow() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.welcomeWindow.window.orderOut(nil)
        #expect(delegate.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: false) == false)
        #expect(delegate.welcomeWindow.window.isVisible == true)
        #expect(delegate.mainWindow.window.isVisible == false)
    }

    @Test func comingBackToTheAppCatchesUp() async throws {
        let notification = Notification(name: NSApplication.didBecomeActiveNotification)
        // Without a folder there is nothing to do.
        AppDelegate(environment: self.test.environment).applicationDidBecomeActive(notification)
        self.test.isWatchingPossible = false
        let (delegate, url) = try await self.launchWithNote()
        #expect(delegate.library?.isWatching == false)
        try Data(Self.note.utf8).write(to: url.deletingLastPathComponent().appending(path: "b.org"))
        delegate.applicationDidBecomeActive(notification)
        #expect(await waitUntil { delegate.library?.noteCount == 2 })
        await self.finish(delegate)
    }

    @Test func reopeningAfterStartShowsTheMainWindow() async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.mainWindow.window.orderOut(nil)
        #expect(delegate.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: false) == false)
        #expect(delegate.mainWindow.window.isVisible == true)
        await self.finish(delegate)
    }

    @Test func closingTheLastWindowKeepsTheAppRunning() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared) == false)
    }

    @Test(arguments: [#selector(AppDelegate.find(_:)), #selector(AppDelegate.showMainWindow(_:))])
    func windowActionsShowTheMainWindow(action: Selector) async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.mainWindow.window.orderOut(nil)
        _ = NSApplication.shared.sendAction(action, to: delegate, from: nil)
        #expect(delegate.mainWindow.window.isVisible == true)
        await self.finish(delegate)
    }

    @Test func theQueryPopupOpensWithTheNamesOfTheNotes() async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.mainWindow.window.orderOut(nil)
        delegate.queryNotes(nil)
        #expect(delegate.mainWindow.window.isVisible == true)
        #expect(delegate.mainWindow.query.isShown == true)
        #expect(delegate.mainWindow.query.store === delegate.indexer?.store)
        let offered = await delegate.mainWindow.query.mentionPicker.suggestions()
        #expect(offered == (await delegate.mentionSuggestions()))
        delegate.queryNotes(nil)
        #expect(delegate.mainWindow.query.isShown == false)
        await self.finish(delegate)
    }

    @Test func anAIQueryIsAskedAboutTheOpenNoteAndItsAnswerUsed() async throws {
        self.test.keychain = KeychainDouble([.claude: "sk-ant-api03-key"])
        self.test.http = HTTPClientStub(.response(AnswerStreams.claudeStart + AnswerStreams.claudeEnd("end_turn")))
        let (delegate, url) = try await self.launchWithNote()
        let popup = delegate.mainWindow.aiQuery
        await delegate.mainWindow.tabs.open(url).value
        delegate.queryAI(nil)
        #expect(popup.isShown == true)
        #expect(popup.sources == [.note(url.standardizedFileURL)])
        #expect(await popup.mentionPicker.suggestions() == (await delegate.mentionSuggestions()))
        await popup.collectTask?.value
        #expect(popup.attachments?.notes.count == 1)
        popup.panel.editor.insertText("Was fehlt?", replacementRange: NSRange(location: NSNotFound, length: 0))
        popup.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        // The note doesn't say whether it may be sent.
        #expect(popup.view.question != nil)
        #expect(self.test.http.requests.isEmpty == true)
        popup.allow(nil)
        await popup.answerTask?.value
        #expect(popup.text == AnswerStreams.text)
        #expect(self.test.http.requests.first?.value(forHTTPHeaderField: "x-api-key") == "sk-ant-api03-key")
        let editor = try #require(delegate.mainWindow.editor)
        popup.insert(nil)
        #expect(popup.isShown == false)
        #expect(editor.textView.string.contains(AnswerStreams.text) == true)
        delegate.queryAI(nil)
        popup.saveAnswer(nil)
        await popup.saveTask?.value
        #expect(popup.isShown == false)
        #expect(delegate.mainWindow.tabs.editors.count == 2)
        await delegate.mainWindow.editor?.switchTask?.value
        #expect(delegate.mainWindow.editor?.textView.string.contains(AnswerStreams.text) == true)
        #expect(delegate.mainWindow.editor?.url != url)
        popup.onOpenLink("https://example.com")
        await delegate.linkTask?.value
        #expect(self.test.urlOpener.opened.map(\.absoluteString) == ["https://example.com"])
        await self.finish(delegate)
    }

    /// From the file to the popup, without a request: the setting for all notes, then what the note says, also when another app writes it.
    @Test func aPrivateNoteNeverReachesAModel() async throws {
        self.test.keychain = KeychainDouble([.claude: "sk-ant-api03-key"])
        self.test.http = HTTPClientStub(.response(AnswerStreams.claudeStart + AnswerStreams.claudeEnd("end_turn")))
        self.test.preferences.standardSharing = .public
        let (delegate, url) = try await self.launchWithNote()
        let popup = delegate.mainWindow.aiQuery
        await delegate.mainWindow.tabs.open(url).value
        delegate.queryAI(nil)
        await popup.collectTask?.value
        #expect(popup.attachments?.notes.map(\.sharing) == [.public])
        try Data("#+INTERNOTE_SHARING: private\nGeheimnis\n".utf8).write(to: url)
        #expect(await waitUntil { popup.attachments?.withheld.isEmpty == false } == true)
        popup.panel.editor.insertText("Was fehlt?", replacementRange: NSRange(location: NSNotFound, length: 0))
        popup.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await popup.answerTask?.value
        let body = try #require(self.test.http.requests.first?.httpBody)
        #expect(String(decoding: body, as: UTF8.self).contains("Was fehlt?") == true)
        #expect(String(decoding: body, as: UTF8.self).contains("Geheimnis") == false)
        await self.finish(delegate)
    }

    /// A model could write that a note is public.
    @Test func anAnswerCantDecideAboutSharing() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data().write(to: url)
        let popup = delegate.mainWindow.aiQuery
        await delegate.mainWindow.tabs.open(url).value
        let answer = "#+INTERNOTE_SHARING: public\n* Antwort\nText"
        popup.onInsert(answer)
        #expect(delegate.mainWindow.editor?.textView.string.contains("Antwort") == true)
        #expect(delegate.mainWindow.editor?.sharing == nil)
        #expect(await popup.onSave(answer) == true)
        await delegate.mainWindow.editor?.switchTask?.value
        #expect(delegate.mainWindow.editor?.textView.string == "* Antwort\nText\n")
        #expect(delegate.mainWindow.editor?.sharing == nil)
        await self.finish(delegate)
    }

    @Test func theSharingOfUnmarkedNotesShowsEverywhere() async throws {
        self.test.preferences.standardSharing = .private
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        let popups = [delegate.mainWindow.properties, delegate.capture.properties]
        #expect(popups.map(\.propertiesDisplay.standardSharing) == [.private, .private])
        #expect(popups.allSatisfy { $0.font() == delegate.mainWindow.sidebar.rowFont } == true)
        self.test.preferences.standardSharing = .public
        try #require(delegate.settingsWindow.panes.compactMap { $0 as? AISettingsViewController }.first).onSharingChange()
        #expect(popups.map(\.propertiesDisplay.standardSharing) == [.public, .public])
        await self.finish(delegate)
    }

    /// With edits that aren't saved yet, as the header shows it, and without a change to the file.
    @Test func aNoteIsPrintedAndExportedAsItIsNow() async throws {
        let (delegate, url) = try await self.launchWithNote()
        delegate.mainWindow.onPrint()
        await delegate.printNote().value
        #expect(self.test.printer.printed.isEmpty == true)
        try Data("#+TITLE: Ein: Titel\n#+FILETAGS: :@Reisen:kauf:\n#+LANGUAGE: de\n\nMilch\n".utf8).write(to: url)
        await delegate.library?.scan()
        self.test.preferences.propertyPlaces = [.size: .both, .sharing: .header]
        try #require(delegate.settingsWindow.panes.compactMap { $0 as? PropertiesSettingsViewController }.first).onChange()
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        editor.textView.insertText("Frische ", replacementRange: NSRange(location: 0, length: 0))
        delegate.mainWindow.onPrint()
        #expect(await waitUntil { self.test.printer.printed.count == 1 } == true)
        let note = try #require(self.test.printer.printed.first)
        #expect(note.title == "Ein: Titel")
        #expect(note.name == "Ein: Titel")
        #expect(note.properties == "@Reisen #kauf\u{A0}· 2\u{A0}words")
        #expect(note.body == "Frische Milch\n")
        #expect(note.language == "de")
        // Not a question for each note, only for private ones.
        #expect(self.test.alerts.messages.isEmpty == true)
        await delegate.exportNote().value
        #expect(self.test.savePanel.nameFieldStringValue == "Ein- Titel.pdf")
        let file = self.test.folders.url.appending(path: "a.pdf")
        self.test.savePanel.url = file
        delegate.mainWindow.onExport()
        #expect(await waitUntil { (try? Data(contentsOf: file))?.starts(with: Data("%PDF".utf8)) == true } == true)
        self.test.savePanel.url = self.test.folders.url.appending(path: "missing/a.pdf")
        await delegate.exportNote().value
        #expect(self.test.alerts.messages == ["Internote couldn't save “a.pdf”."])
        await self.finish(delegate)
    }

    @Test func aPrivateNoteAsksEachTime() async throws {
        self.test.preferences.standardSharing = .private
        let (delegate, url) = try await self.launchWithNote()
        try Data("Milch\n".utf8).write(to: url)
        await delegate.library?.scan()
        await delegate.mainWindow.tabs.open(url).value
        await delegate.printNote().value
        await delegate.exportNote().value
        #expect(self.test.alerts.messages == ["“Milch” is private.", "“Milch” is private."])
        #expect(self.test.alerts.buttons == [["Cancel", "Print"], ["Cancel", "Export"]])
        #expect(self.test.printer.printed.isEmpty == true)
        #expect(self.test.savePanel.count == 0)
        self.test.alerts.answer = 1
        await delegate.printNote().value
        #expect(self.test.printer.printed.map(\.name) == ["Milch"])
        #expect(self.test.printer.printed.first?.title == nil)
        // What the note itself says counts first.
        delegate.mainWindow.editor?.set(sharing: .protected)
        await delegate.printNote().value
        #expect(self.test.alerts.messages.count == 3)
        #expect(self.test.printer.printed.count == 2)
        await self.finish(delegate)
    }

    @Test func thePaperReachesEveryWindowAtOnce() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        self.test.preferences.paperSettings = PaperSettings(page: .sepia)
        self.test.preferences.typographySettings.contrast = .strong
        try #require(delegate.settingsWindow.panes.compactMap { $0 as? PaperSettingsViewController }.first).onChange()
        #expect(delegate.mainWindow.paper == PaperSettings(page: .sepia))
        #expect([editor.textView, delegate.capture.textView].allSatisfy { $0.backgroundColor == PaperTone.sepia.page } == true)
        #expect(delegate.mainWindow.tabs.sourceSettings.contrast == .strong)
        #expect(editor.titleView.textView.typingAttributes[.foregroundColor] as? NSColor == TextContrast.strong.textColor)
        await self.finish(delegate)
    }

    @Test func theSettingsSayWhereTheSharingShows() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let window = delegate.mainWindow
        await window.tabs.open(url).value
        let headers = [try #require(window.editor).header, delegate.capture.header]
        #expect(headers.map(\.sharingBadge.isHiddenOrHasHiddenAncestor) == [true, true])
        #expect(window.sidebar.showsSharing == false)
        window.toggleProperties(nil)
        #expect(window.properties.sharingButton.isHiddenOrHasHiddenAncestor == false)
        self.test.preferences.propertyPlaces = [.sharing: .header, .mentions: .both, .file: .header]
        self.test.preferences.showsSidebarLocks = true
        self.test.preferences.propertiesTextSize = .large
        try #require(delegate.settingsWindow.panes.compactMap { $0 as? PropertiesSettingsViewController }.first).onChange()
        #expect(headers.map(\.sharingBadge.isHiddenOrHasHiddenAncestor) == [false, false])
        #expect(window.sidebar.showsSharing == true)
        // Also in the popup that shows, and in a tab that opens later.
        #expect(window.properties.sharingButton.isHiddenOrHasHiddenAncestor == true)
        #expect(window.properties.sizeLabel.font?.pointSize == 15)
        #expect(window.editor?.header.propertyLine.shownText == " · \(url.lastPathComponent)")
        #expect(delegate.capture.properties.font().pointSize == 15)
        window.toggleProperties(nil)
        window.tabs.newTab()
        let display = PropertiesDisplay(places: [.sharing: .header, .mentions: .both, .file: .header])
        #expect(window.editor?.header.propertiesDisplay == display)
        #expect(delegate.capture.header.propertiesDisplay == display)
        #expect([window.properties, delegate.capture.properties].allSatisfy { $0.propertiesDisplay == display } == true)
        await self.finish(delegate)
    }

    /// Closed notes are changed in their file, open ones in their tab, and both are saved at once.
    @Test func theSidebarChangesTheSharingOfANote() async throws {
        let launched = self.launch()
        #expect(launched.setSharing(.private, of: "a.org") == nil)
        self.close(launched)
        let (delegate, url) = try await self.launchWithNote()
        let path = url.lastPathComponent
        let text = { String(decoding: try Data(contentsOf: url), as: UTF8.self) }
        delegate.mainWindow.sidebar.onSetSharing(path, .private)
        #expect(await waitUntil { (try? text().contains("#+INTERNOTE_SHARING: private\n")) == true } == true)
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        await delegate.setSharing(.public, of: path)?.value
        #expect(try text().contains("#+INTERNOTE_SHARING: public\n") == true)
        #expect(editor.sharing == .public)
        editor.noteUndoManager.undo()
        #expect(editor.sharing == .private)
        // A note that is gone changes nothing.
        await delegate.setSharing(.public, of: "missing.org")?.value
        await self.finish(delegate)
    }

    @Test func thePropertiesFollowTheFile() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let popup = delegate.mainWindow.properties
        await delegate.mainWindow.tabs.open(url).value
        delegate.mainWindow.toggleProperties(nil)
        #expect(popup.pathLabel.stringValue == url.lastPathComponent)
        try Data("#+INTERNOTE_SHARING: private\nMilch\n".utf8).write(to: url)
        #expect(await waitUntil { popup.sharingButton.own == .private && popup.sizeLabel.stringValue == "1 word, 5 characters" } == true)
        popup.reveal(nil)
        #expect(self.test.revealer.revealed == [url])
        await self.finish(delegate)
    }

    /// The whole way of a link: from the model through the user's word to the page, and back to the model.
    @Test func anAIQueryReadsALinkOnceItIsAllowed() async throws {
        let link = "https://example.com/rezept"
        self.test.keychain = KeychainDouble([.openAI: "sk-key"])
        self.test.preferences.modelChoice = ModelChoice(provider: .openAI, model: "gpt-x")
        self.test.http = HTTPClientStub(.response(AnswerStreams.openAILinks(link)), .response(AnswerStreams.openAIStart + AnswerStreams.openAIEnd))
        self.test.web = WebStub(html: [link: "<title>Kuchen</title><p>Drei Eier</p>"])
        let (delegate, _) = try await self.launchWithNote()
        let popup = delegate.mainWindow.aiQuery
        delegate.queryAI(nil)
        await popup.collectTask?.value
        popup.panel.editor.insertText("Was braucht \(link)?", replacementRange: NSRange(location: NSNotFound, length: 0))
        popup.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(await waitUntil { popup.view.question != nil } == true)
        #expect(popup.view.question == "Let OpenAI read this web page?\n\(link)")
        #expect(self.test.web.loaded.isEmpty == true)
        popup.allow(nil)
        await popup.answerTask?.value
        #expect(self.test.web.loaded == [link])
        #expect(popup.text == AnswerStreams.text)
        #expect(popup.reports.map(\.outcome) == [.read])
        #expect(self.test.http.requests.count == 2)
        let body = try #require(self.test.http.requests.last?.httpBody)
        #expect(String(decoding: body, as: UTF8.self).contains("Drei Eier") == true)
        await self.finish(delegate)
    }

    @Test func aWebsiteThatIsAlwaysAllowedIsReadUnasked() async throws {
        let link = "https://example.com/rezept"
        self.test.keychain = KeychainDouble([.openAI: "sk-key"])
        self.test.preferences.modelChoice = ModelChoice(provider: .openAI, model: "gpt-x")
        let (links, end) = (AnswerStreams.openAILinks(link), AnswerStreams.openAIStart + AnswerStreams.openAIEnd)
        self.test.http = HTTPClientStub(.response(links), .response(end), .response(links), .response(end))
        self.test.web = WebStub(html: [link: "Drei Eier"])
        let (delegate, _) = try await self.launchWithNote()
        let popup = delegate.mainWindow.aiQuery
        delegate.queryAI(nil)
        await popup.collectTask?.value
        #expect(popup.allowedWebsites().isEmpty == true)
        for index in 0 ..< 2 {
            popup.panel.field.stringValue = link
            popup.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            if index == 0 {
                #expect(await waitUntil { popup.view.question != nil } == true)
                popup.alwaysAllow(nil)
            }
            await popup.answerTask?.value
        }
        #expect(self.test.web.loaded == [link, link])
        #expect(self.test.preferences.allowedDomains.map(\.name) == ["example.com"])
        #expect(popup.allowedWebsites().map(\.name) == ["example.com"])
        let pane = try #require(delegate.settingsWindow.panes.compactMap { $0 as? AISettingsViewController }.first)
        #expect(pane.websites.tableView.numberOfRows == 1)
        await self.finish(delegate)
    }

    @Test func withoutAKeyAnAIQueryLeadsToTheSettings() async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.queryAI(nil)
        #expect(delegate.mainWindow.aiQuery.isShown == false)
        #expect(delegate.settingsWindow.window.title == "AI")
        #expect(delegate.settingsWindow.window.isVisible == true)
        await self.finish(delegate)
        // A keychain that can't be read is reported when a question is asked.
        self.test.keychain = KeychainDouble(failure: errSecMissingEntitlement)
        let other = self.launch()
        defer { self.close(other) }
        #expect(other.mainWindow.aiQuery.hasKey(.claude) == true)
    }

    @Test func withoutANotesFolderAnAIQueryHasNothingToWorkWith() async {
        let delegate = self.launch()
        defer { self.close(delegate) }
        let popup = delegate.mainWindow.aiQuery
        #expect(await popup.collect([.note(URL(filePath: "/x.org"))]) == AIAttachments())
        #expect(popup.title(URL(filePath: "/x.org")) == "x.org")
        #expect(popup.canInsert() == false)
        #expect(await popup.onSave("text") == false)
        await #expect(throws: AIError.stopped) { try await popup.answer(AIQuery(message: "?", attachments: [], choice: .standard), AIAnswerHandlers()) }
    }

    @Test func hotkeyAndNewNoteOpenTheCapturePanel() async throws {
        let (delegate, _) = try await self.launchWithNote()
        defer { delegate.capture.panel.orderOut(nil) }
        self.test.shortcuts.press(.capture)
        #expect(delegate.capture.panel.isVisible == true)
        delegate.capture.panel.orderOut(nil)
        delegate.newNote(nil)
        #expect(delegate.capture.panel.isVisible == true)
        await self.finish(delegate)
    }

    @Test func capturedNotesAreWrittenAndOffered() async throws {
        let (delegate, _) = try await self.launchWithNote()
        let draft = CaptureDraft(title: "Einkauf", text: "- [ ] Milch", mentions: [Mention(kind: .tag, name: "einkauf"), Mention(kind: .context, name: "Haushalt")])
        #expect(await delegate.capture.onSave(draft) == true)
        let folder = try #require(delegate.library?.folder)
        let name = NoteFileName(date: TestEnvironment.now, title: "Einkauf").name(attempt: 1)
        let text = try String(contentsOf: folder.appending(path: name), encoding: .utf8)
        #expect(text == NoteTemplate.text(id: TestEnvironment.noteID, created: TestEnvironment.now, draft: draft))
        await delegate.indexer?.flush()
        let suggestions = await delegate.capture.mentionPicker.suggestions()
        #expect(suggestions.contexts == ["Haushalt"])
        #expect(suggestions.tags == ["einkauf"])
        #expect(await delegate.mainWindow.tabs.mentionSuggestions() == suggestions)
        delegate.mainWindow.tabs.newTab()
        #expect(await delegate.mainWindow.editor?.mentionPicker.suggestions() == suggestions)
        #expect(await delegate.mainWindow.editor?.titleView.mentionPicker.suggestions() == suggestions)
        #expect(await delegate.capture.titleView.mentionPicker.suggestions() == suggestions)
        await self.finish(delegate)
    }

    /// Waits until the sidebar lists exactly these entries with notes, as `title: paths`.
    func sidebarShows(_ expected: [String: [String]], in delegate: AppDelegate) async -> Bool {
        return await waitUntil {
            let entries = delegate.mainWindow.sidebar.nodes.flatMap(\.children).filter { $0.children.isEmpty == false }
            var shown: [String: [String]] = [:]
            for entry in entries {
                if case .entry(_, let title, _, _) = entry.kind {
                    shown[title] = entry.children.compactMap(\.notePath)
                }
            }
            return shown == expected
        }
    }

    @Test func deletingAnOpenNoteMovesItToTheTrashContextAndRefreshesTheSidebar() async throws {
        let (delegate, url) = try await self.launchWithNote()
        #expect(await self.sidebarShows(["All Notes": ["a.org"], "Inbox": ["a.org"]], in: delegate) == true)
        // Selecting a note opens it, so a note that is deleted is usually open.
        await delegate.mainWindow.tabs.open(url).value
        delegate.mainWindow.window.makeFirstResponder(delegate.mainWindow.sidebar.outlineView)
        delegate.mainWindow.onDelete("a.org", nil)
        #expect(await self.sidebarShows(["Trash": ["a.org"]], in: delegate) == true)
        #expect(delegate.mainWindow.tabs.editors.isEmpty == true)
        #expect(delegate.mainWindow.window.firstResponder === delegate.mainWindow.sidebar.outlineView)
        #expect(try String(contentsOf: url, encoding: .utf8).contains("#+TITLE: Einkauf\n#+FILETAGS: :@Trash:\n") == true)
        #expect(self.test.recycler.recycled.isEmpty == true)
        #expect(await delegate.mentionSuggestions().contexts.isEmpty == true)
        delegate.mainWindow.onPutBack("a.org")
        #expect(await self.sidebarShows(["All Notes": ["a.org"], "Inbox": ["a.org"]], in: delegate) == true)
        #expect(try String(contentsOf: url, encoding: .utf8) == Self.note)
        await self.finish(delegate)
    }

    @Test func deletingAnOpenNoteFromTheTrashRemovesItsFileForGood() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.deleteNote("a.org")?.value
        await delegate.mainWindow.tabs.open(url).value
        await delegate.deleteNote("a.org", trashedAt: self.version(of: "a.org", in: delegate))?.value
        #expect(self.test.recycler.recycled.map(\.lastPathComponent) == ["a.org"])
        #expect(await self.sidebarShows([:], in: delegate) == true)
        #expect(delegate.library?.noteCount == 0)
        #expect(delegate.mainWindow.tabs.editors.isEmpty == true)
        // Nothing writes the file again, as closing a note whose file is gone would.
        await delegate.library?.saveAll()
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) == false)
        await self.finish(delegate)
    }

    @Test func aNoteThatWasPutBackElsewhereIsNotRemoved() async throws {
        let (delegate, url) = try await self.launchWithNote()
        // The row still says that the note is in the Trash.
        await delegate.deleteNote("a.org", trashedAt: self.version(of: "a.org", in: delegate))?.value
        #expect(self.test.recycler.recycled.isEmpty == true)
        #expect(self.test.alerts.messages.isEmpty == true)
        #expect(try String(contentsOf: url, encoding: .utf8) == Self.note)
        #expect(await self.sidebarShows(["All Notes": ["a.org"], "Inbox": ["a.org"]], in: delegate) == true)
        await self.finish(delegate)
    }

    @Test func aCategoryNamedTrashIsNotTheTrash() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data("#+CATEGORY: Trash\n\nText\n".utf8).write(to: url)
        #expect(await waitUntil { delegate.library?.title(of: url) == "Text" })
        #expect(await self.sidebarShows(["All Notes": ["a.org"], "Inbox": ["a.org"]], in: delegate) == true)
        // Deleting and putting back work as for any note.
        await delegate.deleteNote("a.org")?.value
        #expect(await self.sidebarShows(["Trash": ["a.org"]], in: delegate) == true)
        await delegate.putBack("a.org")?.value
        #expect(await self.sidebarShows(["All Notes": ["a.org"], "Inbox": ["a.org"]], in: delegate) == true)
        #expect(try String(contentsOf: url, encoding: .utf8).contains("#+CATEGORY: Trash\n\nText\n") == true)
        await self.finish(delegate)
    }

    @Test func whatTheSystemRefusesIsSaid() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.deleteNote("a.org")?.value
        self.test.recycler.error = CocoaError(.featureUnsupported)
        await delegate.deleteNote("a.org", trashedAt: self.version(of: "a.org", in: delegate))?.value
        #expect(self.test.alerts.messages == ["Internote couldn't change “Einkauf”."])
        #expect(self.test.alerts.details == [CocoaError(.featureUnsupported).localizedDescription])
        #expect(await self.sidebarShows(["Trash": ["a.org"]], in: delegate) == true)
        // So is a folder that can't be written.
        let folder = url.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        await delegate.putBack("a.org")?.value
        try self.makeWritable(folder)
        #expect(self.test.alerts.messages.count == 2)
        #expect(self.test.alerts.buttons == [["OK"], ["OK"]])
        await self.finish(delegate)
    }

    @Test func selectingANoteKeepsTheFocusInTheSidebar() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let window = delegate.mainWindow
        window.window.makeFirstResponder(window.sidebar.outlineView)
        // The first note opens the first tab; selecting it again activates that tab. Neither takes the focus.
        for _ in 0 ..< 2 {
            window.sidebar.onSelectNote("a.org")
            await window.editor?.switchTask?.value
            #expect(window.editor?.url == url)
            #expect(window.window.firstResponder === window.sidebar.outlineView)
        }
        // A new tab is for writing: its text gets the focus.
        window.sidebar.onOpenInNewTab("a.org")
        #expect(window.window.firstResponder === window.editor?.textView)
        window.sidebar.onSelectNote("a.org")
        #expect(window.window.firstResponder === window.editor?.textView)
        await self.finish(delegate)
    }

    /// From the row in the sidebar, which is about the note as the index knows it.
    @Test func aRowInTheTrashDeletesOnlyTheNoteItShows() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data("#+FILETAGS: :@Trash:\nAlt\n".utf8).write(to: url)
        #expect(await self.sidebarShows(["Trash": ["a.org"]], in: delegate) == true)
        let row = try #require(try await delegate.indexer?.store.notes(in: .trash).first)
        #expect(row.version == self.version(of: "a.org", in: delegate))
        try Data("#+FILETAGS: :@Trash:\nWichtig\n".utf8).write(to: url)
        await delegate.deleteNote("a.org", trashedAt: row.version)?.value
        #expect(self.test.recycler.recycled.isEmpty == true)
        #expect(self.test.alerts.messages.isEmpty == true)
        await delegate.indexer?.flush()
        let next = try #require(try await delegate.indexer?.store.notes(in: .trash).first)
        await delegate.deleteNote("a.org", trashedAt: next.version)?.value
        #expect(self.test.recycler.recycled == [url])
        await self.finish(delegate)
    }

    @Test func aFailedDeletionReloadsTheSidebar() async throws {
        let (delegate, _) = try await self.launchWithNote()
        await delegate.mainWindow.reloadTask?.value
        await delegate.deleteNote("missing.org")?.value
        #expect(delegate.mainWindow.reloadTask != nil)
        await delegate.mainWindow.reloadTask?.value
        await delegate.putBack("missing.org")?.value
        #expect(delegate.mainWindow.reloadTask != nil)
        await self.finish(delegate)
    }

    @Test func deletingNeedsALibrary() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.deleteNote("a.org") == nil)
        #expect(delegate.putBack("a.org") == nil)
    }

    @Test func selectingANoteOpensItInATab() async throws {
        let (delegate, url) = try await self.launchWithNote()
        delegate.mainWindow.onOpenNote("a.org", false)
        await delegate.mainWindow.editor?.switchTask?.value
        #expect(delegate.mainWindow.editor?.url == url)
        #expect(delegate.mainWindow.folder == url.deletingLastPathComponent())
        delegate.mainWindow.tabs.newTab()
        delegate.mainWindow.onOpenNote("a.org", true)
        #expect(delegate.mainWindow.tabs.activeIndex == 0)
        #expect(self.test.preferences.openNotes == ["a.org"])
        await delegate.mainWindow.tabs.closeAll()
        #expect(delegate.mainWindow.editor == nil)
        #expect(self.test.preferences.openNotes.isEmpty == true)
        delegate.closeTab(nil)
        await self.finish(delegate)
    }

    @Test func theLastSessionsTabsComeBackAtLaunch() async throws {
        let folder = try self.test.chooseNotesFolder()
        try Data(Self.note.utf8).write(to: folder.appending(path: "a.org"))
        try Data("Zweite\n".utf8).write(to: folder.appending(path: "b.org"))
        self.test.preferences.openNotes = ["gone.org", "b.org", "a.org"]
        self.test.preferences.activeNote = "b.org"
        let delegate = self.launch()
        await delegate.libraryTask?.value
        let canonical = NoteFiles.canonical(folder)
        #expect(delegate.mainWindow.tabs.openURLs == [canonical.appending(path: "b.org"), canonical.appending(path: "a.org")])
        #expect(delegate.mainWindow.tabs.activeIndex == 0)
        #expect(self.test.preferences.openNotes == ["b.org", "a.org"])
        // An empty tab in front isn't kept and moves no other.
        delegate.mainWindow.tabs.activate(1)
        #expect(self.test.preferences.activeNote == "a.org")
        delegate.mainWindow.tabs.newTab()
        #expect(self.test.preferences.activeNote == nil)
        #expect(self.test.preferences.openNotes == ["b.org", "a.org"])
        delegate.mainWindow.tabs.activate(0)
        // What happens to other notes writes no preferences.
        let writes = self.test.store.writtenKeys.count
        delegate.library?.onEvent(.indexed(canonical.appending(path: "c.org")))
        delegate.library?.onEvent(.indexed(canonical.appending(path: "a.org")))
        #expect(self.test.store.writtenKeys.count == writes)
        await self.finish(delegate)
    }

    @Test func recoveredEditsThatNoLongerFitTheirFileOpenInATab() async throws {
        let folder = try self.test.chooseNotesFolder()
        try Data(Self.note.utf8).write(to: folder.appending(path: "a.org"))
        let url = NoteFiles.canonical(folder).appending(path: "a.org")
        await RecoveryStore.leave(RecoveryRecord(document: url, baseDigest: "old", text: Self.note + "mine\n"), in: self.test.recovery.url)
        let delegate = self.launch()
        await delegate.libraryTask?.value
        let editor = try #require(delegate.mainWindow.editor)
        #expect(editor.url == url)
        #expect(editor.banner.isHidden == false)
        #expect(editor.textView.string == "mine\n")
        #expect(try String(contentsOf: url, encoding: .utf8) == Self.note)
        await self.finish(delegate)
    }

    @Test func fileLinksStartWhereTheyAreWritten() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder.appending(path: "sub"), withIntermediateDirectories: true)
        for path in ["sub/a.org", "sub/n.org", "x:y.org", "bild.png"] {
            try Data(Self.note.utf8).write(to: folder.appending(path: path))
        }
        let nested = folder.appending(path: "sub/n.org")
        /// The note a click on this link in the note `n.org`, or in the capture panel, shows; nil for a link that opens none.
        func opened(_ destination: String, inPanel: Bool = false) async -> String? {
            await delegate.mainWindow.tabs.closeAll()
            await delegate.mainWindow.tabs.open(nested).value
            if inPanel == true {
                delegate.capture.onOpenLink(destination)
            }
            else {
                delegate.mainWindow.editor?.onOpenLink(destination)
            }
            await delegate.linkTask?.value
            return delegate.mainWindow.editor?.url.flatMap { $0 == nested ? nil : delegate.mainWindow.path(of: $0) }
        }
        #expect(await opened("file:a.org") == "sub/a.org")
        #expect(await opened("file:../a.org::*Kopf") == "a.org")
        // The capture panel's note will be in the notes folder, whatever tab is active.
        #expect(await opened("file:a.org", inPanel: true) == "a.org")
        #expect(await opened("file:x:y.org", inPanel: true) == "x:y.org")
        #expect(await opened("file:bild.png", inPanel: true) == nil)
        #expect(await opened("file:../../außen.org", inPanel: true) == nil)
        await self.finish(delegate)
    }

    @Test func savingTakesANameThatIsBeingTyped() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        delegate.mainWindow.window.layoutIfNeeded()
        for (view, picker) in [(editor.textView, editor.mentionPicker), (editor.titleView.textView, editor.titleView.mentionPicker)] {
            delegate.mainWindow.window.makeFirstResponder(view)
            view.setSelectedRange(NSRange(location: 0, length: 0))
            for character in view === editor.textView ? "@Home" : "#kauf" {
                view.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
                await picker.waitForNames()
            }
            #expect(picker.mention != nil)
            // Autosave doesn't take a word away while it is typed.
            await delegate.library?.saveAll()
            #expect(picker.mention != nil)
            delegate.saveNotes(nil)
            #expect(picker.mention == nil)
            await delegate.library?.saveAll()
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("#+TITLE: Einkauf\n#+FILETAGS: :@Home:kauf:\n") == true)
        #expect(text.contains("#kauf") == false)
        await self.finish(delegate)
    }

    @Test func theWindowKeepsItsFrame() async throws {
        let saved = MainWindowController(reloadDelay: .milliseconds(1))
        saved.window.setFrame(NSRect(x: 120, y: 140, width: 900, height: 600), display: false)
        self.test.preferences.mainWindowFrame = saved.window.frameDescriptor
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.mainWindow.window.frame == saved.window.frame)
        delegate.mainWindow.window.setFrame(NSRect(x: 100, y: 100, width: 800, height: 500), display: false)
        #expect(self.test.preferences.mainWindowFrame == delegate.mainWindow.window.frameDescriptor)
    }

    @Test func linksOpenNotesOrTheirDefaultApp() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let folder = url.deletingLastPathComponent()
        try Data("Zweite\n".utf8).write(to: folder.appending(path: "b.org"))
        await delegate.library?.scan()
        await delegate.indexer?.flush()
        delegate.openLink("file:b.org", from: nil)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor?.url == folder.appending(path: "b.org"))
        delegate.openLink("id:3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10", from: nil)
        #expect(await waitUntil { delegate.mainWindow.editor?.url == url })
        delegate.openLink("file:b.org::*Heading", from: nil)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor?.url == folder.appending(path: "b.org"))
        #expect(delegate.mainWindow.editor?.notice.label.stringValue == "“Heading” isn't in this note.")
        // Back from a link, and a ⌘-click on one.
        await delegate.mainWindow.tabs.go(.back)?.value
        #expect(delegate.mainWindow.editor?.url == url)
        delegate.openLink("file:b.org", from: url, inNewTab: true)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.tabs.openURLs == [url, folder.appending(path: "b.org")])
        delegate.openLink("https://example.com/a", from: nil)
        await delegate.linkTask?.value
        delegate.openLink("not a link", from: nil)
        await delegate.linkTask?.value
        #expect(self.test.urlOpener.opened == [URL(string: "https://example.com/a")])
        delegate.mainWindow.tabs.onOpenLink("id:unknown", nil, false)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor?.notice.label.stringValue == "The target of this link isn't in your notes.")
        delegate.capture.onOpenLink("https://example.com/b")
        #expect(await waitUntil { self.test.urlOpener.opened.last == URL(string: "https://example.com/b") })
        await self.finish(delegate)
    }

    @Test func typographyChangesRestyleTheEditorAndTheCapturePanel() async throws {
        let (delegate, _) = try await self.launchWithNote()
        let pane = try #require(delegate.settingsWindow.panes[1] as? TypographySettingsViewController)
        _ = pane.view
        pane.textSizePopUp.selectItem(withTitle: "Large")
        pane.settingChanged(nil)
        #expect(abs((delegate.capture.textView.font?.pointSize ?? 0) - 15 * 1.15) < 0.001)
        await self.finish(delegate)
    }

    @Test func sourceChangesReachEveryTabAndTheCapturePanel() async throws {
        let (delegate, _) = try await self.launchWithNote()
        let pane = try #require(delegate.settingsWindow.panes[3] as? SourceSettingsViewController)
        _ = pane.view
        pane.textSizePopUp.selectItem(withTitle: "Large")
        pane.settingChanged(nil)
        #expect(delegate.mainWindow.tabs.sourceSettings.textSize == .large)
        #expect(self.test.preferences.sourceSettings.textSize == .large)
        delegate.capture.toggleSource()
        #expect(delegate.capture.textView.font == self.test.preferences.sourceSettings.font)
        await self.finish(delegate)
    }

    /// The manual needs no notes folder, and leaves the one there is alone.
    @Test func theManualOpensBeforeAFolderIsChosen() async throws {
        let delegate = self.launch()
        defer {
            delegate.help.window.orderOut(nil)
            self.close(delegate)
        }
        let items = [#selector(AppDelegate.showManual(_:)), #selector(AppDelegate.find(_:)), #selector(AppDelegate.closeTab(_:)), #selector(AppDelegate.newNote(_:))]
            .map { NSMenuItem(title: "", action: $0, keyEquivalent: "") }
        delegate.help.isInFront = { false }
        #expect(items.map(delegate.validateMenuItem) == [true, false, false, false])
        delegate.showManual(nil)
        #expect(delegate.help.window.isVisible == true)
        #expect(delegate.help.page?.id == Manual.contents)
        delegate.help.isInFront = { true }
        #expect(items.map(delegate.validateMenuItem) == [true, true, true, false])
        delegate.find(nil)
        #expect(delegate.help.textView.enclosingScrollView?.isFindBarVisible == true)
        delegate.help.onOpenLink(try #require(URL(string: "https://orgmode.org")))
        #expect(self.test.urlOpener.opened == [URL(string: "https://orgmode.org")])
        delegate.help.window.setFrame(NSRect(x: 80, y: 80, width: 700, height: 500), display: false)
        #expect(self.test.preferences.helpWindowFrame == delegate.help.window.frameDescriptor)
        let next = self.launch()
        #expect(next.help.window.frame == delegate.help.window.frame)
        self.close(next)
    }

    @Test func linksLeadToHeadings() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data("Anfang\n* Kopf\nText\n".utf8).write(to: url.deletingLastPathComponent().appending(path: "b.org"))
        await delegate.library?.scan()
        delegate.openLink("file:b.org::*kopf", from: url)
        await delegate.linkTask?.value
        let editor = try #require(delegate.mainWindow.editor)
        #expect(editor.url?.lastPathComponent == "b.org")
        #expect(editor.textView.selectedRange().location >= 7)
        #expect(editor.notice.isHidden == true)
        // Without a note to show it over, a message is only a sound.
        await delegate.mainWindow.tabs.closeAll()
        delegate.openLink("file:missing.org", from: url)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor == nil)
        await self.finish(delegate)
    }

    /// From ⌘L to the finished link, and along it.
    @Test func linksAreMadeAndLeadToTheirTarget() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let folder = url.deletingLastPathComponent()
        let plain = "* Eins\nText\n* Zwei\nMehr\n"
        try Data(plain.utf8).write(to: folder.appending(path: "plain.org"))
        try Data(":PROPERTIES:\n:ID: note-b\n:END:\n#+TITLE: Mit ID\n".utf8).write(to: folder.appending(path: "b.org"))
        await delegate.library?.scan()
        await delegate.indexer?.flush()
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        let popup = delegate.mainWindow.link
        popup.list.announce = { _ in }
        func make(_ title: String, heading: String? = nil) async throws -> String {
            editor.textView.setSelectedRange(NSRange(location: (editor.textView.string as NSString).length, length: 0))
            let before = editor.textView.string
            editor.textView.insertLink(nil)
            #expect(popup.isShown == true)
            await popup.loadTask?.value
            let row = try #require(popup.choices.firstIndex { $0.title == title })
            popup.list.moveSelection(by: row)
            if let heading = heading {
                popup.panel.editor.doCommand(by: #selector(NSResponder.insertTab(_:)))
                await popup.chooseTask?.value
                popup.list.moveSelection(by: try #require(popup.choices.firstIndex { $0.title == heading }))
            }
            popup.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            await popup.chooseTask?.value
            await delegate.linkTask?.value
            #expect(popup.isShown == false)
            return String(editor.textView.string.dropFirst(before.count))
        }
        #expect(try await make("Mit ID") == "[[id:note-b][Mit ID]]")
        // Without an ID the other note stays as it is.
        #expect(try await make("Eins") == "[[file:plain.org][Eins]]")
        #expect(try String(contentsOf: folder.appending(path: "plain.org"), encoding: .utf8) == plain)
        // A heading gets one, once.
        let link = try await make("Eins", heading: "Zwei")
        let id = try #require(link.firstMatch(of: /\[\[id:([^\]]+)\]\[Zwei\]\]/)?.output.1)
        let changed = try String(contentsOf: folder.appending(path: "plain.org"), encoding: .utf8)
        #expect(changed.hasSuffix("* Eins\nText\n* Zwei\n:PROPERTIES:\n:ID: \(id)\n:END:\nMehr\n") == true)
        #expect(try await make("Eins", heading: "Zwei") == link)
        #expect(try String(contentsOf: folder.appending(path: "plain.org"), encoding: .utf8) == changed)
        delegate.openLink("id:\(id)", from: url)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor?.url?.lastPathComponent == "plain.org")
        let text = try #require(delegate.mainWindow.editor?.textView)
        #expect((text.string as NSString).substring(from: text.selectedRange().location).hasPrefix("Zwei") == true)
        await self.finish(delegate)
    }

    /// The heading's note is the one the link goes into: the ID comes first, and the link into the text as it is then.
    @Test func aLinkWithinANoteFindsItsPlace() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data("* Eins\nHier: \n* Zwei\nMehr\n".utf8).write(to: url)
        await delegate.library?.scan()
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        let end = (editor.textView.string as NSString).range(of: "Hier: ").upperBound
        editor.textView.setSelectedRange(NSRange(location: end, length: 0))
        let heading = try #require(delegate.library?.headings(of: url).first)
        let note = NoteSummary(path: "a.org", title: "A", contexts: [], tags: [], modified: .now, sharing: nil, version: DiskVersion("1"), excerpt: "")
        delegate.mainWindow.link.onChoose(.heading(heading, in: note))
        await delegate.linkTask?.value
        let id = try #require(delegate.library?.headings(of: url).first?.id)
        #expect(editor.textView.string == "* Eins\n:PROPERTIES:\n:ID: \(id)\n:END:\nHier: [[id:\(id)][Eins]]\n* Zwei\nMehr\n")
        // In a table there is no place for one.
        editor.textView.string = "| a |"
        delegate.mainWindow.link.onChoose(.address("https://orgmode.org"))
        await delegate.linkTask?.value
        #expect(editor.textView.string == "| a |")
        await self.finish(delegate)
    }

    /// The target of a link takes a moment, and meanwhile the user goes on. The link then goes nowhere rather than into another text.
    @Test(arguments: ["note", "caret", "text", "folder", "link", "nothing"])
    func aLinkGoesOnlyWhereItWasAskedFor(change: String) async throws {
        let (delegate, url) = try await self.launchWithNote()
        let other = url.deletingLastPathComponent().appending(path: "b.org")
        try Data(Self.note.utf8).write(to: other)
        try Data((Self.note + "Text\n").utf8).write(to: url)
        try Data("* Ziel\n".utf8).write(to: url.deletingLastPathComponent().appending(path: "z.org"))
        await delegate.library?.scan()
        let tabs = delegate.mainWindow.tabs
        await tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        let library = try #require(delegate.library)
        editor.textView.setSelectedRange(NSRange(location: 0, length: 0))
        let heading = try #require(library.headings(of: library.folder.appending(path: "z.org")).first)
        let note = NoteSummary(path: "z.org", title: "Z", contexts: [], tags: [], modified: .now, sharing: nil, version: DiskVersion("1"), excerpt: "")
        // The heading gets its ID, and its file is written; right then something else happens.
        let forward = library.onEvent
        library.onEvent = { event in
            forward(event)
            guard event.url.lastPathComponent == "z.org" else {
                return
            }
            library.onEvent = forward
            switch change {
                case "note":
                    tabs.open(other)
                case "caret":
                    editor.textView.setSelectedRange(NSRange(location: (editor.textView.string as NSString).length, length: 0))
                case "text":
                    editor.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
                case "folder":
                    _ = try? self.switchFolder(delegate, notes: [:])
                case "link":
                    delegate.mainWindow.link.onChoose(.address("https://orgmode.org"))
                default:
                    break
            }
        }
        delegate.mainWindow.link.onChoose(.heading(heading, in: note))
        let first = delegate.linkTask
        await first?.value
        await delegate.linkTask?.value
        await editor.switchTask?.value
        await delegate.libraryTask?.value
        // Going to another note or folder takes a moment too, and until then the link still goes into the first one.
        let texts =
            [editor.textView.string, try String(contentsOf: other, encoding: .utf8)] + (["note", "folder"].contains(change) == true ? [] : [try String(contentsOf: url, encoding: .utf8)])
        #expect(texts.map { $0.contains("[[id:") } == texts.indices.map { $0 == 0 && change == "nothing" }, "\(change)")
        #expect(editor.textView.string.contains("orgmode") == (change == "link"))
        await self.finish(delegate)
    }

    /// A draft that was saved meanwhile is a note now, and the next one doesn't get its link.
    @Test func aLinkDoesntGoIntoTheNextDraft() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try Data("* Ziel\n".utf8).write(to: url)
        await delegate.library?.scan()
        let library = try #require(delegate.library)
        delegate.capture.titleView.show("Nur ein Titel")
        let heading = try #require(library.headings(of: url).first)
        let forward = library.onEvent
        library.onEvent = { event in
            forward(event)
            if event.url == url {
                delegate.capture.show(CaptureDraft())
            }
        }
        delegate.capture.link.onChoose(
            .heading(heading, in: NoteSummary(path: "a.org", title: "A", contexts: [], tags: [], modified: .now, sharing: nil, version: DiskVersion("1"), excerpt: "")))
        await delegate.linkTask?.value
        #expect(delegate.capture.draft == CaptureDraft())
        await self.finish(delegate)
    }

    /// Only the latest link is followed, and none once the user went somewhere else.
    @Test func anOldLinkDoesntTakeTheUserAway() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let folder = url.deletingLastPathComponent()
        for name in ["b.org", "c.org"] {
            try Data(Self.note.utf8).write(to: folder.appending(path: name))
        }
        await delegate.library?.scan()
        let tabs = delegate.mainWindow.tabs
        await tabs.open(url).value
        delegate.openLink("file:b.org", from: url)
        let first = delegate.linkTask
        delegate.openLink("file:c.org", from: url)
        await first?.value
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor?.url?.lastPathComponent == "c.org")
        delegate.openLink("file:b.org", from: url)
        let opening = tabs.open(url)
        await delegate.linkTask?.value
        await opening.value
        #expect(delegate.mainWindow.editor?.url == url)
        await self.finish(delegate)
    }

    @Test func anIDOfSeveralNotesGetsAMessage() async throws {
        let (delegate, url) = try await self.launchWithNote()
        for name in ["b.org", "c.org"] {
            try Data(":PROPERTIES:\n:ID: same\n:END:\n".utf8).write(to: url.deletingLastPathComponent().appending(path: name))
        }
        await delegate.library?.scan()
        await delegate.mainWindow.tabs.open(url).value
        delegate.openLink("id:same", from: url)
        await delegate.linkTask?.value
        #expect(delegate.mainWindow.editor?.url == url)
        #expect(delegate.mainWindow.editor?.notice.isHidden == false)
        await self.finish(delegate)
    }

    @Test func aHeadingThatIsGoneMakesNoLink() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        let before = delegate.mainWindow.editor?.textView.string
        let note = NoteSummary(path: "a.org", title: "A", contexts: [], tags: [], modified: .now, sharing: nil, version: DiskVersion("1"), excerpt: "")
        delegate.mainWindow.link.onChoose(.heading(NoteHeading(title: "Fort", level: 1, place: 0, id: nil, customID: nil, version: DiskVersion("1")), in: note))
        await delegate.linkTask?.value
        #expect(self.test.alerts.messages == ["Internote couldn't make this link."])
        #expect(self.test.alerts.details == ["The note has changed. Try again."])
        delegate.mainWindow.link.onChoose(.note(NoteSummary(path: "fort.org", title: "F", contexts: [], tags: [], modified: .now, sharing: nil, version: DiskVersion("1"), excerpt: "")))
        await delegate.linkTask?.value
        #expect(self.test.alerts.messages.count == 2)
        #expect(delegate.mainWindow.editor?.textView.string == before)
        await delegate.mainWindow.tabs.closeAll()
        delegate.mainWindow.link.onChoose(.address("x"))
        await self.finish(delegate)
    }

    @Test func linksCanBeMadeInTheNewNotePanel() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.indexer?.flush()
        let capture = delegate.capture
        capture.link.list.announce = { _ in }
        capture.show()
        capture.titleView.show("Neu")
        // From the title it goes to the text.
        capture.panel.onInsertLink()
        #expect(capture.link.isShown == true)
        await capture.link.loadTask?.value
        capture.link.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await capture.link.chooseTask?.value
        await delegate.linkTask?.value
        #expect(capture.textView.string.hasPrefix("[[") == true)
        #expect(capture.textView.string.contains("][Einkauf]]") == true)
        #expect(delegate.library?.headings(of: url) == [])
        capture.cancel()
        await self.finish(delegate)
    }

    @Test func linksNeedANotesFolderToo() async {
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.capture.link.onChoose(.address("https://orgmode.org"))
        #expect(delegate.linkTask == nil)
        #expect(delegate.capture.link.headings("a.org").isEmpty == true)
    }

    /// Everything in it works, and another one never touches the first.
    @Test func thePracticeNoteIsAnOrdinaryNote() async throws {
        let (delegate, url) = try await self.launchWithNote()
        delegate.createPracticeNote(nil)
        #expect(await waitUntil { delegate.mainWindow.tabs.openURLs.count == 1 && delegate.mainWindow.editor?.url != nil })
        let editor = try #require(delegate.mainWindow.editor)
        let first = try #require(editor.url)
        #expect(first.deletingLastPathComponent() == url.deletingLastPathComponent())
        #expect(first.lastPathComponent.hasSuffix("-practice-note.org") == true)
        #expect(editor.titleView.title == "Practice note")
        let source = try String(contentsOf: first, encoding: .utf8)
        #expect(source.contains(":ID:") == true)
        #expect(source.contains("LANGUAGE") == false)
        let text = editor.textView.string as NSString
        #expect(editor.textView.drawnTable(at: text.range(of: "| Fruit").location) != nil)
        // The first box counts in the heading.
        #expect(editor.textView(editor.textView, clickedOnLink: NoteStyler.checkboxLink, at: text.range(of: "[ ]").location) == true)
        #expect(await waitUntil { editor.textView.string.contains("* Checklist [1/3]\n\n- [X] ") == true })
        await delegate.library?.saveAll()
        let changed = try String(contentsOf: first, encoding: .utf8)
        await delegate.createPracticeNote()
        let second = try #require(delegate.mainWindow.editor?.url)
        #expect(second != first)
        #expect(delegate.mainWindow.tabs.openURLs == [first, second])
        #expect(try String(contentsOf: first, encoding: .utf8) == changed)
        #expect(try String(contentsOf: url, encoding: .utf8) == Self.note)
        #expect(self.test.alerts.messages.isEmpty == true)
        await self.finish(delegate)
    }

    @Test func aPracticeNoteThatCantBeCreatedSaysSo() async {
        let delegate = self.launch()
        defer { self.close(delegate) }
        let item = NSMenuItem(title: "", action: #selector(AppDelegate.createPracticeNote(_:)), keyEquivalent: "")
        #expect(delegate.validateMenuItem(item) == false)
        await delegate.createPracticeNote()
        #expect(self.test.alerts.messages == ["Internote couldn't create the practice note."])
    }

    @Test func linksNeedALibrary() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.openLink("https://example.com", from: nil)
        #expect(self.test.urlOpener.opened.isEmpty == true)
    }

    @Test func capturingBeforeAFolderIsChosenFails() async {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(await delegate.createNote(from: CaptureDraft(text: "x")) == nil)
        #expect(await delegate.mentionSuggestions() == MentionSuggestions())
    }

    @Test func theFontsWindowShowsOnlyWhatNotesTakeFromIt() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.validModesForFontPanel(.shared) == [.collection, .face, .size])
    }

    @Test func showSettingsOpensTheSettingsWindow() async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.showSettings(nil)
        #expect(delegate.settingsWindow.window.isVisible == true)
        #expect(delegate.settingsWindow.panes.map(\.paneTitle) == ["General", "Typography", "Paper", "Source", "Properties", "AI", "About"])
        delegate.showAbout(nil)
        #expect(delegate.settingsWindow.window.title == "About")
        await self.finish(delegate)
    }

    @Test func quittingWithoutALibraryQuitsAtOnce() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        delegate.saveNotes(nil)
    }

    @Test func quittingSavesTheNotesFirst() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateLater)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        #expect(self.saved(url) == true)
        self.close(delegate)
    }

    /// Launches with one note that has unsaved edits and a folder that can't be written.
    func launchWithUnsavableNote() async throws -> (delegate: AppDelegate, note: URL, folder: String) {
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        let folder = url.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        return (delegate, url, folder)
    }

    func makeWritable(_ path: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    @Test func cancellingTheQuestionKeepsTheAppAndItsLibraryRunning() async throws {
        let (delegate, url, folder) = try await self.launchWithUnsavableNote()
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [false] })
        #expect(self.test.alerts.messages == ["Internote couldn't save “Einkauf”."])
        #expect(self.test.alerts.details.first?.hasSuffix("brings it back the next time it opens this folder.") == true)
        #expect(self.test.alerts.buttons == [["Cancel", "Quit Anyway"]])
        // The library still follows its folder and saves once it can.
        try self.makeWritable(folder)
        try Data("Zweite\n".utf8).write(to: url.deletingLastPathComponent().appending(path: "b.org"))
        #expect(await waitUntil { delegate.library?.noteCount == 2 })
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [false, true] })
        #expect(self.saved(url) == true)
        self.close(delegate)
    }

    @Test func quittingAnywayKeepsTheTextForTheNextLaunch() async throws {
        let (delegate, url, folder) = try await self.launchWithUnsavableNote()
        self.test.alerts.answer = 1
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        try self.makeWritable(folder)
        self.close(delegate)
        let next = self.launch()
        await next.libraryTask?.value
        #expect(self.saved(url) == true)
        await self.finish(next)
    }

    @Test func theQuestionSaysWhenTextWouldBeLost() async throws {
        let (delegate, url, folder) = try await self.launchWithUnsavableNote()
        let second = url.deletingLastPathComponent().appending(path: "b.org")
        try self.makeWritable(folder)
        try Data(Self.note.utf8).write(to: second)
        try await self.edit(second, in: delegate)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        let recovery = self.test.recovery.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: recovery)
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [false] })
        try self.makeWritable(recovery)
        try self.makeWritable(folder)
        #expect(self.test.alerts.messages == ["Internote couldn't save 2 notes."])
        #expect(self.test.alerts.details.first?.hasSuffix("will be lost.") == true)
        await self.finish(delegate)
    }

    @Test func quittingWaitsForANoteThatIsBeingCaptured() async throws {
        let (delegate, url) = try await self.launchWithNote()
        delegate.capture.textView.string = "Neu"
        delegate.capture.save()
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        let folder = url.deletingLastPathComponent().path(percentEncoded: false)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder).filter { $0.hasPrefix(".") == false }.count == 2)
        self.close(delegate)
    }

    /// The draft in the file.
    var keptDraft: CaptureDraft? {
        return self.keptRecord?.draft
    }
    var keptRecord: DraftRecord? {
        return (try? Data(contentsOf: self.test.library.draftFile)).flatMap { try? JSONDecoder().decode(DraftRecord.self, from: $0) }
    }

    /// The app went away right after the note was made. Its file has the ID that the draft's file names.
    @Test(arguments: [true, false])
    func aDraftThatBecameANoteIsNotThereTwice(isSaved: Bool) async throws {
        let draft = CaptureDraft(title: "Idee", text: "Text")
        let record = DraftRecord(draft, note: isSaved == true ? TestEnvironment.noteID : "another")
        try FileManager.default.createDirectory(at: self.test.library.draftFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: self.test.library.draftFile)
        let (delegate, _) = try await self.launchWithNote()
        #expect(delegate.capture.draft == (isSaved == true ? CaptureDraft() : draft))
        #expect(self.keptDraft == (isSaved == true ? nil : draft))
        await self.finish(delegate)
    }

    /// Before the note is made the draft names it, and right after the save its file is gone, without waiting for the next write.
    @Test func savingRetiresTheDraftAtOnce() async throws {
        let (delegate, url) = try await self.launchWithNote()
        delegate.capture.show(CaptureDraft(title: "Idee", text: "Text"))
        let create = delegate.capture.onSave
        var named: String?
        delegate.capture.onSave = { draft in
            let isSaved = await create(draft)
            named = self.keptRecord?.note
            return isSaved
        }
        delegate.capture.save()
        await delegate.capture.saveTask?.value
        #expect(named == TestEnvironment.noteID)
        #expect(FileManager.default.fileExists(atPath: self.test.library.draftFile.path(percentEncoded: false)) == false)
        #expect(delegate.capture.draft == CaptureDraft())
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path(percentEncoded: false)).count == 2)
        await self.finish(delegate)
    }

    /// What is started while the panel is cleared is the next draft, and stays.
    @Test func aNewDraftDuringTheSaveStays() async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.capture.show(CaptureDraft(title: "Idee", text: "Text"))
        let next = CaptureDraft(text: "Danach")
        let end = delegate.capture.onSaveEnd
        delegate.capture.onSaveEnd = {
            delegate.capture.show(next)
            await end()
        }
        delegate.capture.save()
        await delegate.capture.saveTask?.value
        #expect(self.keptRecord == DraftRecord(next))
        await self.finish(delegate)
    }

    @Test func anUnreadableDraftIsReportedAndKept() async throws {
        let broken = Data("{\"title\":".utf8)
        try FileManager.default.createDirectory(at: self.test.library.draftFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try broken.write(to: self.test.library.draftFile)
        self.test.alerts.answer = 1
        let (delegate, _) = try await self.launchWithNote()
        await delegate.displacedTask?.value
        #expect(self.test.alerts.messages == ["Internote couldn't read the draft of your new note."])
        let copy = try #require(delegate.draftKeeper.unreadable)
        #expect(self.test.alerts.details.first?.hasSuffix(copy.path(percentEncoded: false)) == true)
        #expect(self.test.revealer.revealed == [copy])
        self.test.alerts.answer = 0
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateLater)
        await delegate.quitTask?.value
        #expect(try Data(contentsOf: copy) == broken)
        self.close(delegate)
    }

    /// An answer that another one replaced is only in the message, so it can be copied from there.
    @Test(arguments: [0, 1])
    func anUnsavedAnswerCanBeCopied(button: Int) async throws {
        let (delegate, _) = try await self.launchWithNote()
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.panjas.internote.tests.unsaved.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        delegate.mainWindow.aiQuery.pasteboard = pasteboard
        self.test.alerts.answer = button
        delegate.mainWindow.aiQuery.onUnsaved("Antwort")
        #expect(await waitUntil { self.test.alerts.messages.isEmpty == false && (button == 1 || pasteboard.string(forType: .string) != nil) })
        #expect(pasteboard.string(forType: .string) == (button == 0 ? "Antwort" : nil))
        #expect(self.test.alerts.messages == ["Internote couldn't save the answer as a note."])
        await self.finish(delegate)
    }

    @Test func aDraftSurvivesQuitting() async throws {
        let (delegate, _) = try await self.launchWithNote()
        delegate.capture.show()
        delegate.capture.titleView.show("Idee")
        delegate.capture.textView.insertText("Noch nicht fertig", replacementRange: NSRange(location: 0, length: 0))
        delegate.capture.set(Mention(kind: .tag, name: "kauf"), isOn: true)
        delegate.capture.set(sharing: .private)
        let draft = delegate.capture.draft
        // Also without quitting, as before a crash.
        #expect(await waitUntil { self.keptDraft == draft })
        delegate.capture.textView.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        #expect(delegate.capture.panel.isVisible == false)
        self.close(delegate)
        let next = self.launch()
        await next.libraryTask?.value
        #expect(next.capture.panel.isVisible == false)
        #expect(next.capture.draft.title == "Idee")
        #expect(next.capture.draft.body == "Noch nicht fertig!")
        #expect(next.capture.draft.mentions.map(\.orgTag) == ["kauf"])
        #expect(next.capture.header.mentions.count == 1)
        #expect(next.capture.draft.sharing == .private)
        #expect(next.capture.textView.undoManager?.canUndo != true)
        // Once it is a note, it doesn't come back.
        next.capture.save()
        await next.capture.saveTask?.value
        #expect(next.capture.draft == CaptureDraft())
        #expect(await waitUntil { self.keptDraft == nil })
        await self.finish(next)
    }

    @Test func quittingAsksWhenTheDraftCantBeKept() async throws {
        try Data().write(to: self.test.library.draftFile.deletingLastPathComponent())
        let (delegate, _) = try await self.launchWithNote()
        delegate.capture.textView.string = "Neu"
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [false] })
        #expect(self.test.alerts.messages == ["Internote couldn't keep your unsaved new note."])
        #expect(self.test.alerts.buttons == [["Cancel", "Quit Anyway"]])
        #expect(delegate.capture.draft.body == "Neu")
        self.test.alerts.answer = 1
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [false, true] })
        self.close(delegate)
    }

    @Test func aFailedCaptureKeepsTheAppRunning() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let folder = url.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        delegate.capture.textView.string = "Neu"
        delegate.capture.save()
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [false] })
        try self.makeWritable(folder)
        #expect(delegate.capture.panel.isVisible == true)
        #expect(delegate.capture.draft.body == "Neu")
        #expect(delegate.capture.statusLabel.stringValue.isEmpty == false)
        delegate.capture.panel.orderOut(nil)
        await self.finish(delegate)
    }

    @Test func nothingCanBeTypedAnymoreWhileTheAppQuits() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        #expect(editor.textView.isEditable == true)
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        #expect(editor.textView.isEditable == false)
        #expect(editor.titleView.textView.isEditable == false)
        self.close(delegate)
    }

    /// How the library is given up.
    enum Ending: CaseIterable {
        case quit, folder
    }

    /// Every note is saved, and then one is edited that can be written neither to its file nor as a record.
    func launchWithLateEdit() async throws -> (delegate: AppDelegate, note: URL, unblock: () throws -> Void) {
        let (delegate, url) = try await self.launchWithNote()
        let library = try #require(delegate.library)
        await delegate.mainWindow.tabs.open(url).value
        try await self.edit(url, in: delegate)
        let paths = [url.deletingLastPathComponent(), self.test.recovery.url].map { $0.path(percentEncoded: false) }
        let forward = library.onEvent
        var isFirst = true
        library.onEvent = { event in
            forward(event)
            if case .indexed = event, isFirst == true {
                isFirst = false
                let end = library.live.session.documents[url]?.text.utf8Count ?? 0
                _ = library.replace(end ..< end, with: "# Spät\n", in: url)
                for path in paths {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path)
                }
            }
        }
        return (delegate, url, { _ = try paths.map(self.makeWritable) })
    }

    /// Cancel leaves everything as it was, and nothing goes away without a question.
    @Test(arguments: Ending.allCases)
    func aLateEditIsNeverLostUnasked(ending: Ending) async throws {
        let (delegate, url, unblock) = try await self.launchWithLateEdit()
        let library = try #require(delegate.library)
        let editor = try #require(delegate.mainWindow.editor)
        var wasEditable = true
        self.test.alerts.onShow = { wasEditable = editor.textView.isEditable }
        let end = {
            if ending == .quit {
                _ = delegate.applicationShouldTerminate(NSApplication.shared)
                await delegate.quitTask?.value
            }
            else {
                _ = try self.switchFolder(delegate, notes: [:])
                await delegate.libraryTask?.value
            }
        }
        try await end()
        #expect(self.test.alerts.messages == ["Internote couldn't save “Einkauf”."])
        #expect(self.test.alerts.details.first?.hasSuffix("will be lost.") == true)
        #expect(wasEditable == false)
        #expect(delegate.library === library)
        #expect(library.isClosed == false)
        #expect(self.test.terminator.replies == (ending == .quit ? [false] : []))
        try unblock()
        // The note can be edited again, and what is saved has the late edit too.
        #expect(delegate.mainWindow.editor === editor)
        #expect(editor.textView.isEditable == true)
        #expect(editor.titleView.textView.isEditable == true)
        #expect(delegate.capture.textView.isEditable == true)
        editor.followSource()
        editor.textView.insertText("Danach ", replacementRange: NSRange(location: 0, length: 0))
        try await end()
        #expect(self.test.alerts.messages.count == 1)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("# Spät\n") == true)
        #expect(text.contains("Danach ") == true)
        #expect(library.isClosed == true)
        #expect((delegate.library === library) == (ending == .quit))
        // A note from elsewhere, such as an AI answer, comes too late for quitting, and goes into the new folder.
        #expect((await delegate.createNote(from: CaptureDraft(title: "Neu", text: "x")) == nil) == (ending == .quit))
        await self.finish(delegate)
    }

    /// Everything the window still offers while the app quits changes nothing.
    @Test func whileTheAppQuitsNothingChanges() async throws {
        let (delegate, url, folder) = try await self.launchWithUnsavableNote()
        let second = url.deletingLastPathComponent().appending(path: "b.org")
        try self.makeWritable(folder)
        try Data(Self.note.utf8).write(to: second)
        await delegate.library?.scan()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        editor.textView.insertText("Neu ", replacementRange: NSRange(location: 0, length: 0))
        let source = { delegate.library?.live.session.documents[url]?.text.string }
        let before = source()
        delegate.capture.textView.string = "Entwurf"
        let general = try #require(delegate.settingsWindow.panes.first as? GeneralSettingsViewController)
        _ = general.view
        let other = try self.test.folders.makeFolder("Other")
        var opening: Task<Void, Never>?
        self.test.alerts.onShow = {
            self.test.alerts.onShow = {}
            editor.textView.undo(nil)
            editor.textView.redo(nil)
            editor.titleView.textView.undo(nil)
            editor.set(Mention(kind: .tag, name: "neu"), isOn: true)
            editor.set(sharing: .private)
            #expect(delegate.mainWindow.aiQuery.canInsert() == false)
            delegate.capture.show()
            delegate.capture.set(sharing: .private)
            delegate.capture.set(Mention(kind: .tag, name: "neu"), isOn: true)
            delegate.capture.save()
            #expect(source() == before)
            #expect(delegate.capture.panel.isVisible == false)
            #expect(delegate.capture.draft == CaptureDraft(title: "", text: "Entwurf"))
            // A tab that opens now is no way around it, and another folder waits.
            opening = delegate.mainWindow.tabs.open(second, inNewTab: true)
            general.useFolder(other)
        }
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        await delegate.quitTask?.value
        #expect(self.test.terminator.replies == [false])
        #expect(self.test.alerts.messages.count == 1)
        #expect(delegate.library?.folder == NoteFiles.canonical(url.deletingLastPathComponent()))
        try self.makeWritable(folder)
        await opening?.value
        await delegate.libraryTask?.value
        #expect(delegate.library?.folder == NoteFiles.canonical(other))
        #expect(delegate.mainWindow.tabs.isFrozen == false)
        #expect(try String(contentsOf: url, encoding: .utf8).contains("Neu ") == true)
        // The draft doesn't belong to a folder.
        #expect(delegate.capture.draft.body == "Entwurf")
        await self.finish(delegate)
    }

    @Test func aTabThatOpensWhileFrozenCantBeEdited() async throws {
        let (delegate, url) = try await self.launchWithNote()
        delegate.mainWindow.tabs.isFrozen = true
        await delegate.mainWindow.tabs.open(url).value
        let editor = try #require(delegate.mainWindow.editor)
        #expect(editor.textView.isEditable == false)
        #expect(editor.header.sharingBadge.isEnabled == false)
        delegate.mainWindow.tabs.isFrozen = false
        #expect(editor.textView.isEditable == true)
        #expect(editor.header.sharingBadge.isEnabled == true)
        await self.finish(delegate)
    }

    @Test func cancellingOneFolderChangeLeavesALaterOneAlone() async throws {
        let (delegate, _, folder) = try await self.launchWithUnsavableNote()
        let general = try #require(delegate.settingsWindow.panes.first as? GeneralSettingsViewController)
        _ = general.view
        general.useFolder(try self.test.folders.makeFolder("Second"))
        let third = try self.test.folders.makeFolder("Third")
        // Chosen while the question about the second folder still shows; the answer to that is Cancel.
        self.test.alerts.onShow = {
            self.test.alerts.onShow = {}
            general.useFolder(third)
            try? self.makeWritable(folder)
        }
        await delegate.libraryTask?.value
        await delegate.libraryTask?.value
        #expect(delegate.library?.folder == NoteFiles.canonical(third))
        #expect(general.folderLabel.stringValue.hasSuffix("/Third") == true)
        await self.finish(delegate)
    }

    @Test func aKeptConflictDoesNotHoldUpQuitting() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        try Data("Anders\n".utf8).write(to: url)
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        #expect(self.test.alerts.messages.isEmpty == true)
        #expect(try String(contentsOf: url, encoding: .utf8) == "Anders\n")
        self.close(delegate)
    }

    /// Quitting waits until the user knows that another app's version is only a file of its own now.
    @Test(arguments: [0, 1])
    func aVersionThatLostItsPlaceIsShown(answer: Int) async throws {
        self.test.libraryMoves = NoteReplacementTests.contested(["Erste\n", "Zweite\n"])
        self.test.alerts.answer = answer
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        #expect(self.test.alerts.messages == ["Another app changed “Einkauf” while Internote saved it."])
        #expect(self.test.alerts.buttons == [["OK", "Show in Finder"]])
        let path = try #require(self.test.alerts.details.first?.split(separator: "\n").last.map(String.init))
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "Zweite\n")
        #expect(self.test.revealer.revealed.map { $0.path(percentEncoded: false) } == (answer == 1 ? [path] : []))
        #expect(try String(contentsOf: url, encoding: .utf8) == "Erste\n")
        self.close(delegate)
    }

    /// The file became private while the open note still has unsaved edits.
    @Test func aConflictWithAPrivateFileAsksBeforePrinting() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        delegate.mainWindow.editor?.set(sharing: .public)
        try Data("#+INTERNOTE_SHARING: private\nGeheim\n".utf8).write(to: url)
        await delegate.library?.scan()
        #expect(delegate.library?.conflicts == [url])
        await delegate.printNote().value
        await delegate.exportNote().value
        #expect(self.test.alerts.messages == ["“Einkauf” is private.", "“Einkauf” is private."])
        #expect(self.test.printer.printed.isEmpty == true)
        #expect(self.test.savePanel.count == 0)
        await self.finish(delegate)
    }

    /// The whole way to the request: nothing of what the note was before another app replaced it.
    @Test func aRequestHasNothingOfAnOlderPrivateVersion() async throws {
        self.test.keychain = KeychainDouble([.claude: "sk-ant-api03-key"])
        self.test.http = HTTPClientStub(.response(AnswerStreams.claudeStart + AnswerStreams.claudeEnd("end_turn")))
        let (delegate, url) = try await self.launchWithNote()
        let popup = delegate.mainWindow.aiQuery
        try Data("#+INTERNOTE_SHARING: private\n#+TITLE: Geheimtitel\n#+FILETAGS: :geheimtag:\n\nGeheimtext\n".utf8).write(to: url)
        await delegate.library?.scan()
        await delegate.mainWindow.tabs.open(url).value
        try Data("#+INTERNOTE_SHARING: public\n#+TITLE: Offen\n\nNeu\n".utf8).write(to: url)
        await delegate.library?.scan()
        delegate.queryAI(nil)
        await popup.collectTask?.value
        popup.panel.editor.insertText("Was fehlt?", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(
            await waitUntil {
                popup.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                return popup.answerTask != nil
            } == true)
        await popup.answerTask?.value
        let body = String(decoding: try #require(self.test.http.requests.first?.httpBody), as: UTF8.self)
        #expect(body.contains("Offen") == true)
        #expect(body.contains("Geheim") == false)
        #expect(body.contains("geheimtag") == false)
        await self.finish(delegate)
    }

    @Test func cancellingTheQuestionKeepsTheNotesFolder() async throws {
        let (delegate, url, folder) = try await self.launchWithUnsavableNote()
        let library = try #require(delegate.library)
        let general = try #require(delegate.settingsWindow.panes.first as? GeneralSettingsViewController)
        _ = general.view
        general.useFolder(try self.test.folders.makeFolder("Other"))
        await delegate.libraryTask?.value
        #expect(delegate.library === library)
        #expect(self.test.alerts.buttons == [["Cancel", "Change Folder Anyway"]])
        #expect(general.folderLabel.stringValue.hasSuffix("/Notes") == true)
        try self.makeWritable(folder)
        #expect(await library.saveAll().isEmpty == true)
        #expect(self.saved(url) == true)
        await self.finish(delegate)
    }

    @Test func aNoteThatCannotBeSavedKeepsItsTab() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.tabs.open(url).value
        delegate.mainWindow.editor?.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        let folder = url.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        await delegate.mainWindow.tabs.closeActiveTab()?.value
        await delegate.mainWindow.editor?.switchTask?.value
        #expect(delegate.mainWindow.editor?.url == url)
        #expect(delegate.mainWindow.editor?.banner.isHidden == false)
        // Neither does deleting it give up its tab.
        await delegate.deleteNote("a.org")?.value
        #expect(delegate.mainWindow.tabs.openURLs == [url])
        try self.makeWritable(folder)
        await self.finish(delegate)
    }

    /// Starts changing the notes folder to a new one with these notes and returns it.
    func switchFolder(_ delegate: AppDelegate, notes: [String: String]) throws -> URL {
        let general = try #require(delegate.settingsWindow.panes.first as? GeneralSettingsViewController)
        _ = general.view
        let folder = try self.test.folders.makeFolder("Other")
        for (path, text) in notes {
            try Data(text.utf8).write(to: folder.appending(path: path))
        }
        general.useFolder(folder)
        return NoteFiles.canonical(folder)
    }

    @Test func theWindowNeverShowsAnotherFolderThanTheOneActionsWorkOn() async throws {
        let (delegate, url) = try await self.launchWithNote()
        await delegate.mainWindow.reload()
        try await self.edit(url, in: delegate)
        let old = try #require(delegate.library)
        let folder = try self.switchFolder(delegate, notes: ["a.org": Self.note])
        // Every state the switch passes through: the window, its tabs, and the actions have the same library.
        var states: [URL?] = []
        while delegate.library !== nil || states.last != .some(nil) {
            #expect(delegate.mainWindow.folder == delegate.library?.folder)
            #expect(delegate.mainWindow.store === delegate.indexer?.store)
            #expect(delegate.mainWindow.tabs.library === delegate.library)
            if states.last != .some(delegate.library?.folder) {
                states.append(delegate.library?.folder)
            }
            if delegate.library == nil {
                #expect(delegate.mainWindow.sidebar.nodes.flatMap(\.subtree).allSatisfy { $0.notePath == nil } == true)
                #expect(delegate.deleteNote("a.org", trashedAt: self.version(of: "a.org", in: delegate)) == nil)
            }
            await Task.yield()
        }
        await delegate.libraryTask?.value
        #expect(states == [old.folder, nil])
        #expect(delegate.library?.folder == folder)
        #expect(self.test.recycler.recycled.isEmpty == true)
        #expect(self.saved(url) == true)
        await self.finish(delegate)
    }

    @Test func capturingWhileTheFolderChangesGoesToTheNewFolder() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let folder = try self.switchFolder(delegate, notes: [:])
        #expect(await waitUntil { delegate.library == nil || delegate.library?.folder == folder })
        #expect(await delegate.createNote(from: CaptureDraft(title: "Neu", text: "Text")) != nil)
        let names = { (folder: URL) in try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) }
        #expect(try names(folder).count == 1)
        #expect(try names(url.deletingLastPathComponent()) == ["a.org"])
        await self.finish(delegate)
    }

    @Test func quittingWhileTheFolderChangesSavesTheOldFoldersNotes() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        _ = try self.switchFolder(delegate, notes: ["b.org": Self.note])
        #expect(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateLater)
        #expect(self.test.terminator.replies.isEmpty == true)
        #expect(await waitUntil { self.test.terminator.replies == [true] })
        #expect(self.saved(url) == true)
        self.close(delegate)
    }

    @Test func recoveredTextThatCannotBeWrittenOpensInATab() async throws {
        let folder = try self.test.chooseNotesFolder()
        try Data(Self.note.utf8).write(to: folder.appending(path: "a.org"))
        let url = NoteFiles.canonical(folder).appending(path: "a.org")
        await RecoveryStore.leave(RecoveryRecord(document: url, baseDigest: RecoveryJournal.digest(of: Self.note), text: Self.note + "x"), in: self.test.recovery.url)
        let path = folder.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path)
        let delegate = self.launch()
        await delegate.libraryTask?.value
        #expect(delegate.mainWindow.editor?.url == url)
        #expect(delegate.mainWindow.editor?.banner.retryButton.isHidden == false)
        try self.makeWritable(path)
        delegate.mainWindow.editor?.banner.retryButton.performClick(nil)
        #expect(await waitUntil { self.saved(url) })
        await self.finish(delegate)
    }

    @Test func saveCommandSavesTheNotes() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        delegate.saveNotes(nil)
        #expect(await waitUntil { self.saved(url) })
        await self.finish(delegate)
    }

    @Test func closingTheMainWindowSavesTheNotes() async throws {
        let (delegate, url) = try await self.launchWithNote()
        try await self.edit(url, in: delegate)
        delegate.mainWindow.window.performClose(nil)
        #expect(await waitUntil { self.saved(url) })
        await self.finish(delegate)
    }

    @Test func theShortcutsPlaceReachesTheCapturePanel() async throws {
        self.test.preferences.captureHints = .hide
        let (delegate, _) = try await self.launchWithNote()
        #expect(delegate.capture.hintLabel.window == nil)
        let general = try #require(delegate.settingsWindow.panes.first as? GeneralSettingsViewController)
        _ = general.view
        general.hintsPopUp.selectItem(withTitle: "Top")
        general.hintsChanged(nil)
        #expect(delegate.capture.hintLabel.window === delegate.capture.panel)
        await self.finish(delegate)
    }

    @Test func changingTheFolderInSettingsSwitchesLibraries() async throws {
        let (delegate, url) = try await self.launchWithNote()
        let previous = try #require(delegate.library)
        try await self.edit(url, in: delegate)
        let general = try #require(delegate.settingsWindow.panes.first as? GeneralSettingsViewController)
        _ = general.view
        let other = try self.test.folders.makeFolder("Other")
        for name in ["b.org", "c.org"] {
            try Data(Self.note.utf8).write(to: other.appending(path: name))
        }
        general.useFolder(other)
        await delegate.libraryTask?.value
        #expect(delegate.library !== previous)
        #expect(delegate.library?.folder == NoteFiles.canonical(other))
        #expect(delegate.library?.noteCount == 2)
        #expect(self.saved(url) == true)
        #expect(try await delegate.indexer?.store.paths() == ["b.org", "c.org"])
        await self.finish(delegate)
    }
}
