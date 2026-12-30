import AppKit
import IntertextHost

/// The main window: the sidebar with its search field and the tree of entries and their notes, and the open notes in tabs.
///
/// The title bar is drawn to Rex's measurements (`TitleBarView`) above the sidebar and the tabs, under a transparent system
/// title bar without a title, so only the window buttons are the system's; they are moved to where Rex has them.
///
/// Index changes arrive in bursts, one per note while the folder is scanned, so reloads are coalesced: the first change
/// schedules one reload after `reloadDelay`, and changes until then join it.
@MainActor
internal final class MainWindowController: NSObject, NSWindowDelegate, NSSearchFieldDelegate, NSMenuItemValidation {
    internal static let initialSize = NSSize(width: 1_000, height: 640)
    internal static let minimumSize = NSSize(width: 720, height: 400)

    internal let window: NSWindow
    internal let sidebar = SidebarViewController()
    internal let tabs: NoteTabsController
    internal let titleBar: TitleBarView
    internal let split = NSSplitViewController()
    internal let query = QueryController()
    internal let aiQuery = AIQueryController()
    internal let properties = PropertiesController()
    internal let link = LinkController()
    internal let popups: PopupSwitcher
    /// Called when the user closes the window.
    internal var onClose: () -> Void = {}
    /// Called with the note to delete and, when it is in the Trash already, the version of its file the user saw.
    internal var onDelete: (String, DiskVersion?) -> Void = { _, _ in }
    internal var onPutBack: (String) -> Void = { _ in }
    /// Called to print the active tab's note, or to export it as a PDF.
    internal var onPrint: () -> Void = {}
    internal var onExport: () -> Void = {}
    /// Called with a note's path and the sharing chosen for it in the sidebar.
    internal var onSetSharing: (String, NoteSharing?) -> Void = { _, _ in }
    /// Called with a note's path to open in the active tab, or with `true` in a new tab.
    internal var onOpenNote: (String, Bool) -> Void = { _, _ in }
    /// The index the window shows; nil shows nothing. Rows of the one before are gone at once, so none can be acted on.
    internal var store: NoteIndexStore? {
        didSet {
            if self.store !== oldValue {
                self.loading?.cancel()
                self.sidebar.show(SidebarContent())
                self.sidebar.hasFailed = false
            }
            self.query.store = self.store
            self.link.store = self.store
            self.scheduleReload()
        }
    }
    internal private(set) var reloadTask: Task<Void, Never>?
    private var reloadCount = 0
    /// The latest reload whose result shows.
    private var shownReload = 0
    /// Reads what the sidebar shows next.
    private var loading: Task<SidebarContent, any Error>?
    /// The paper tones of the title bar, the sidebar, and the notes.
    internal var paper = PaperSettings() {
        didSet {
            self.titleBar.paper = self.paper
            self.sidebar.tone = self.paper.sidebar
            self.tabs.tone = self.paper.page
            // It shows in the gap between the sidebar and the page.
            self.window.backgroundColor = self.paper.sidebar.sidebar ?? .windowBackgroundColor
        }
    }
    /// The notes folder, to find a tab's note in the sidebar.
    internal var folder: URL?
    /// Called with the window's frame, as `frameDescriptor` writes it, whenever it moved or resized.
    internal var onFrameChange: (String) -> Void = { _ in }
    private let reloadDelay: Duration
    private var sidebarObservation: NSKeyValueObservation?
    internal init(reloadDelay: Duration = .milliseconds(100), settings: TypographySettings = .standard) {
        self.reloadDelay = reloadDelay
        self.tabs = NoteTabsController(settings: settings)
        self.titleBar = TitleBarView(tabBar: self.tabs.tabBar)
        self.popups = PopupSwitcher(popups: [self.properties, self.query, self.aiQuery, self.link])
        let content = NSViewController()
        content.view = NSView()
        self.window = NSWindow(contentViewController: content)
        super.init()
        let split = self.split
        content.addChild(split)
        for view in [self.titleBar, split.view] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.view.addSubview(view)
        }
        NSLayoutConstraint.activate([
            self.titleBar.topAnchor.constraint(equalTo: content.view.topAnchor),
            self.titleBar.leadingAnchor.constraint(equalTo: content.view.leadingAnchor),
            self.titleBar.trailingAnchor.constraint(equalTo: content.view.trailingAnchor),
            split.view.topAnchor.constraint(equalTo: self.titleBar.bottomAnchor),
            split.view.leadingAnchor.constraint(equalTo: content.view.leadingAnchor),
            split.view.trailingAnchor.constraint(equalTo: content.view.trailingAnchor),
            split.view.bottomAnchor.constraint(equalTo: content.view.bottomAnchor)
        ])
        self.titleBar.sidebarButton.target = self
        self.titleBar.sidebarButton.action = #selector(self.showOrHideSidebar(_:))
        for (button, action) in [(self.titleBar.backButton, #selector(self.goBack(_:))), (self.titleBar.forwardButton, #selector(self.goForward(_:)))] {
            button.target = self
            button.action = action
            button.isEnabled = false
        }
        self.tabs.onHistoryChange = { [weak self] canGoBack, canGoForward in
            self?.titleBar.backButton.isEnabled = canGoBack
            self?.titleBar.forwardButton.isEnabled = canGoForward
        }
        self.titleBar.propertiesButton.onPress(self, #selector(self.clickedPropertiesButton(_:)))
        self.titleBar.queryButton.onPress(self, #selector(self.clickedQueryButton(_:)))
        self.titleBar.aiQueryButton.onPress(self, #selector(self.clickedAIQueryButton(_:)))
        self.properties.onVisibilityChange = { [weak self] isVisible in
            self?.titleBar.propertiesButton.isFilled = isVisible
        }
        self.query.onVisibilityChange = { [weak self] isVisible in
            self?.titleBar.queryButton.isFilled = isVisible
        }
        self.aiQuery.onVisibilityChange = { [weak self] isVisible in
            self?.titleBar.aiQueryButton.isFilled = isVisible
        }
        self.properties.properties = { [weak self] in
            return self?.noteProperties
        }
        self.properties.onSetSharing = { [weak self] sharing in
            self?.editor?.set(sharing: sharing)
        }
        self.properties.onRemoveMention = { [weak self] mention in
            if let editor = self?.editor, editor.canEditHeader == true {
                editor.set(mention, isOn: false)
            }
        }
        self.tabs.onInsertLink = { [weak self] editor in
            if let self = self {
                self.popups.toggle(self.link) {
                    self.link.show(over: self.window) { [weak editor] in
                        return editor?.textView.caretOnScreen
                    }
                }
            }
        }
        self.link.openNote = { [weak self] in
            return self?.editor?.url.flatMap { self?.path(of: $0) }
        }
        self.query.onOpen = { [weak self] path, inNewTab in
            self?.onOpenNote(path, inNewTab)
        }
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: self.sidebar)
        sidebarItem.minimumThickness = 220
        // The sidebar starts below the title bar, which spans the whole window.
        sidebarItem.allowsFullHeightLayout = false
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(NSSplitViewItem(viewController: self.tabs))
        // The sidebar also opens for a search and closes when its edge is dragged to the side, so its button follows the sidebar itself.
        self.sidebarObservation = sidebarItem.observe(\.isCollapsed) { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.titleBar.sidebarButton.isFilled = self?.split.splitViewItems.first?.isCollapsed == false
            }
        }
        self.window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        TitleBarView.prepare(self.window)
        self.window.isReleasedWhenClosed = false
        self.window.title = String(localized: "Internote")
        self.window.setContentSize(Self.initialSize)
        self.window.contentMinSize = Self.minimumSize
        self.window.delegate = self
        self.sidebar.loadViewIfNeeded()
        self.sidebar.searchField.delegate = self
        self.sidebar.onRetry = { [weak self] in
            self?.scheduleReload()
        }
        // Without tabs the focus starts in the sidebar's list; a tab takes it for its text.
        self.window.initialFirstResponder = self.sidebar.outlineView
        self.sidebar.onSelectNote = { [weak self] path in
            self?.keepingSidebarFocus {
                self?.onOpenNote(path, false)
            }
        }
        self.sidebar.onOpenInNewTab = { [weak self] path in
            self?.onOpenNote(path, true)
        }
        self.tabs.onActivate = { [weak self] url in
            self?.sidebar.reveal(url.flatMap { self?.path(of: $0) })
        }
        self.sidebar.onDelete = { [weak self] path, version in
            self?.onDelete(path, version)
        }
        self.sidebar.onPutBack = { [weak self] path in
            self?.onPutBack(path)
        }
        self.sidebar.onSetSharing = { [weak self] path, sharing in
            self?.onSetSharing(path, sharing)
        }
        self.window.center()
    }

    /// The active tab's editor; nil without tabs.
    internal var editor: NoteEditorController? {
        return self.tabs.activeEditor
    }

    /// Puts the window where `frameDescriptor` says, as saved before.
    internal func restoreFrame(_ descriptor: String) -> Void {
        self.window.setFrame(from: descriptor)
    }

    internal func windowDidMove(_ notification: Notification) {
        self.onFrameChange(self.window.frameDescriptor)
    }

    internal func windowDidResize(_ notification: Notification) {
        TitleBarView.placeButtons(of: self.window)
        self.popups.shown?.panel.place()
        self.onFrameChange(self.window.frameDescriptor)
    }

    internal func windowDidBecomeKey(_ notification: Notification) {
        TitleBarView.placeButtons(of: self.window)
        self.popups.windowDidBecomeKey()
    }

    internal func windowDidResignKey(_ notification: Notification) {
        TitleBarView.placeButtons(of: self.window)
    }

    internal func windowDidExitFullScreen(_ notification: Notification) {
        TitleBarView.placeButtons(of: self.window)
    }

    private var isSidebarFocused: Bool {
        return (self.window.firstResponder as? NSView)?.isDescendant(of: self.sidebar.view) == true
    }

    /// Runs a change of the tabs that starts in the sidebar. A tab that becomes active takes the focus for its text, and the
    /// next press of a Delete key would delete text there instead of the selected note, so a focused sidebar keeps the focus.
    private func keepingSidebarFocus<Result>(_ change: () -> Result) -> Result {
        let isSidebarFocused = self.isSidebarFocused
        let result = change()
        if isSidebarFocused == true {
            self.window.makeFirstResponder(self.sidebar.outlineView)
        }
        return result
    }

    /// Closes the tab of a note that is being deleted, keeping the focus in the sidebar.
    @discardableResult
    internal func closeDeletedNote(at url: URL) -> Task<Void, Never>? {
        self.sidebar.releaseSelectedNote()
        return self.keepingSidebarFocus {
            return self.tabs.closeDeleted(url)
        }
    }

    /// The path the sidebar lists a note under, relative to the notes folder; nil outside it.
    internal func path(of url: URL) -> String? {
        guard let folder = self.folder?.standardizedFileURL.path(percentEncoded: false) else {
            return nil
        }
        let path = url.standardizedFileURL.path(percentEncoded: false)
        let prefix = folder.hasSuffix("/") == true ? folder : folder + "/"
        return path.hasPrefix(prefix) == true ? String(path.dropFirst(prefix.count)) : nil
    }

    internal func show() -> Void {
        self.window.makeKeyAndOrderFront(nil)
        TitleBarView.placeButtons(of: self.window)
    }

    /// Puts the focus in the sidebar's search field, showing the sidebar when it is collapsed.
    internal func focusSearch() -> Void {
        self.show()
        self.split.splitViewItems.first?.isCollapsed = false
        self.window.makeFirstResponder(self.sidebar.searchField)
    }

    /// Opens the popup for structured queries under its button, or closes it.
    internal func toggleQuery() -> Void {
        self.toggle(self.query, under: self.titleBar.queryButton)
    }

    internal func toggleAIQuery() -> Void {
        self.toggle(self.aiQuery, under: self.titleBar.aiQueryButton)
    }

    /// File › Properties…: the active tab's note.
    @objc internal func toggleProperties(_ sender: Any?) -> Void {
        self.toggle(self.properties, under: self.titleBar.propertiesButton)
    }

    private func toggle(_ popup: any ButtonPopup, under button: NSButton) -> Void {
        self.popups.toggle(popup) {
            self.show()
            popup.show(over: self.window, under: button)
        }
    }

    @objc internal func clickedPropertiesButton(_ sender: Any?) -> Void {
        self.popups.clicked(self.properties) {
            self.toggleProperties(sender)
        }
    }

    @objc internal func clickedQueryButton(_ sender: Any?) -> Void {
        self.popups.clicked(self.query, toggle: self.toggleQuery)
    }

    @objc internal func clickedAIQueryButton(_ sender: Any?) -> Void {
        self.popups.clicked(self.aiQuery, toggle: self.toggleAIQuery)
    }

    /// What the popup shows of the active tab's note.
    private var noteProperties: NoteProperties? {
        return self.editor?.properties { self.path(of: $0) ?? $0.lastPathComponent }
    }

    /// The text typed in the search field.
    internal var searchText: String {
        return self.sidebar.searchField.stringValue
    }

    // MARK: - Loading

    /// Reloads soon, once for every change until then.
    internal func scheduleReload() -> Void {
        guard self.reloadTask == nil else {
            return
        }
        let delay = self.reloadDelay
        self.reloadTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            // One that is still running ends first: otherwise none ever would while changes keep coming.
            _ = await self?.loading?.result
            self?.reloadTask = nil
            await self?.reload()
        }
    }

    /// Shows what the index has for the search text. Reloads can overlap: none shows after a newer one did, or once its index or its text are not the
    /// ones in the window anymore, in which case it is cancelled too. When the index can't be read, what shows stays, with a word about it; one
    /// that was closed has nothing to show anymore.
    internal func reload() async -> Void {
        if self.query.isShown == true {
            self.query.reload()
        }
        self.reloadCount += 1
        let number = self.reloadCount
        guard let store = self.store else {
            self.sidebar.show(SidebarContent())
            return
        }
        let text = self.searchText
        let loading = Task { try await store.sidebar(matching: text) }
        self.loading = loading
        let result = await loading.result
        if number == self.reloadCount {
            self.loading = nil
        }
        guard number > self.shownReload, self.store === store, self.searchText == text else {
            return
        }
        self.shownReload = number
        switch result {
            case .success(let content):
                self.sidebar.hasFailed = false
                self.sidebar.show(content)
            case .failure(let error) where error as? SQLiteError == .closed:
                self.sidebar.show(SidebarContent())
            case .failure(let error):
                // One that was cancelled says nothing about the index.
                self.sidebar.hasFailed = self.sidebar.hasFailed || error is CancellationError == false
        }
    }

    // MARK: - Actions

    /// Shows the active note's whole source, or the note again (⌘.).
    @objc internal func toggleSource(_ sender: Any?) -> Void {
        self.editor?.toggleSource()
    }

    @objc internal func printNote(_ sender: Any?) -> Void {
        self.onPrint()
    }

    @objc internal func exportNote(_ sender: Any?) -> Void {
        self.onExport()
    }

    /// File › Sharing: gives the active tab's note the sharing of the menu item.
    @objc internal func setSharing(_ sender: NSMenuItem) -> Void {
        self.editor?.set(sharing: sender.sharing)
    }

    /// Opens or closes the sidebar (⌘B). The split view controller isn't in the responder chain while the window itself has the
    /// focus, so the menu item reaches it through here. A sidebar that closes while it has the focus gives it to the note, or to
    /// the window without one; AppKit would pick any control that is left.
    @objc internal func showOrHideSidebar(_ sender: Any?) -> Void {
        if self.split.splitViewItems.first?.isCollapsed == false, self.isSidebarFocused == true {
            self.window.makeFirstResponder(self.editor?.textView)
        }
        self.split.toggleSidebar(sender)
    }

    /// Show Sidebar and Show Source read Hide while the sidebar or the source shows; Show Source, Sharing, Print, and Export need a note, and Back and
    /// Forward a step in the active tab's history. A popup for queries would still list the note as it was, so its sharing can't be changed behind one;
    /// the one for properties does it itself.
    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
            case #selector(self.showOrHideSidebar(_:)):
                let isCollapsed = self.split.splitViewItems.first?.isCollapsed == true
                menuItem.title = isCollapsed == true ? String(localized: "Show Sidebar") : String(localized: "Hide Sidebar")
                return true
            case #selector(self.toggleSource(_:)):
                let isShowingSource = self.editor?.isShowingSource == true
                menuItem.title = isShowingSource == true ? String(localized: "Hide Source") : String(localized: "Show Source")
                return self.editor?.url != nil
            case #selector(self.goBack(_:)):
                return self.titleBar.backButton.isEnabled
            case #selector(self.goForward(_:)):
                return self.titleBar.forwardButton.isEnabled
            case #selector(self.printNote(_:)), #selector(self.exportNote(_:)):
                return self.editor?.url != nil
            case #selector(self.setSharing(_:)):
                let canSet = self.editor?.canEditHeader == true && self.popups.shown == nil
                menuItem.state = canSet == true && menuItem.sharing == self.editor?.sharing ? .on : .off
                return canSet
            default:
                return true
        }
    }

    @objc internal func goBack(_ sender: Any?) -> Void {
        self.tabs.go(.back)
    }

    @objc internal func goForward(_ sender: Any?) -> Void {
        self.tabs.go(.forward)
    }

    @objc internal func newTab(_ sender: Any?) -> Void {
        self.tabs.newTab()
    }

    /// Closes the active tab; without tabs, closes the window.
    @objc internal func closeTab(_ sender: Any?) -> Void {
        if self.tabs.editors.isEmpty == true {
            self.window.performClose(sender)
        }
        else {
            self.tabs.closeActiveTab()
        }
    }

    @objc internal func selectNextTab(_ sender: Any?) -> Void {
        self.tabs.activate(offset: 1)
    }

    @objc internal func selectPreviousTab(_ sender: Any?) -> Void {
        self.tabs.activate(offset: -1)
    }

    internal func controlTextDidChange(_ notification: Notification) {
        // Nobody waits for the notes of the text before.
        self.loading?.cancel()
        self.scheduleReload()
    }

    internal func windowWillClose(_ notification: Notification) {
        self.popups.close()
        self.onClose()
    }
}
