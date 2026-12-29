import AppKit

/// Builds the AppKit menus: Internote, File, Edit, Format, View, Window, and Help.
@MainActor
internal enum MainMenu {
    internal static func install(in host: any MainMenuHosting, actions: any AppMenuActions) -> Void {
        let windowMenu = Self.windowMenu(actions: actions)
        let helpMenu = Self.helpMenu(actions: actions)
        let mainMenu = NSMenu()
        let menus = [
            Self.appMenu(actions: actions), Self.fileMenu(actions: actions), Self.editMenu(actions: actions), Self.formatMenu(), Self.viewMenu(), windowMenu, helpMenu
        ]
        for menu in menus {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            mainMenu.addItem(item)
        }
        host.mainMenu = mainMenu
        host.windowsMenu = windowMenu
        host.helpMenu = helpMenu
    }

    private static func appMenu(actions: any AppMenuActions) -> NSMenu {
        let menu = NSMenu(title: String(localized: "Internote"))
        menu.addItem(Self.item(String(localized: "About Internote"), action: #selector(AppMenuActions.showAbout(_:)), key: "", target: actions))
        menu.addItem(Self.item(String(localized: "Check for Updates…"), action: #selector(AppMenuActions.checkForUpdates(_:)), key: "", target: actions))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Settings…"), action: #selector(AppMenuActions.showSettings(_:)), key: ",", target: actions))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Hide Internote"), action: #selector(NSApplication.hide(_:)), key: "h"))
        menu.addItem(
            Self.item(
                String(localized: "Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), key: "h",
                modifiers: [.command, .option]))
        menu.addItem(Self.item(String(localized: "Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), key: ""))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Quit Internote"), action: #selector(NSApplication.terminate(_:)), key: "q"))
        return menu
    }

    private static func fileMenu(actions: any AppMenuActions) -> NSMenu {
        let menu = NSMenu(title: String(localized: "File"))
        menu.addItem(Self.item(String(localized: "New Note"), action: #selector(AppMenuActions.newNote(_:)), key: "n", target: actions))
        menu.addItem(Self.item(String(localized: "New Tab"), action: #selector(MainWindowController.newTab(_:)), key: "t"))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Close Tab"), action: #selector(AppMenuActions.closeTab(_:)), key: "w"))
        menu.addItem(Self.item(String(localized: "Close Window"), action: #selector(NSWindow.performClose(_:)), key: "w", modifiers: [.command, .shift]))
        menu.addItem(Self.item(String(localized: "Save"), action: #selector(AppMenuActions.saveNotes(_:)), key: "s", target: actions))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Properties…"), action: #selector(MainWindowController.toggleProperties(_:)), key: "p", modifiers: [.command, .shift]))
        menu.addItem(Self.sharingItem())
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Export as PDF…"), action: #selector(MainWindowController.exportNote(_:)), key: ""))
        menu.addItem(Self.item(String(localized: "Print…"), action: #selector(MainWindowController.printNote(_:)), key: "p"))
        return menu
    }

    /// Whether the note may leave Internote, for the note in the key window.
    private static func sharingItem() -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: "Sharing"), action: nil, keyEquivalent: "")
        let menu = NSMenu(title: item.title)
        for choice in NoteSharing.menuItems(target: nil, action: #selector(MainWindowController.setSharing(_:))) {
            menu.addItem(choice)
        }
        item.submenu = menu
        return item
    }

    private static func editMenu(actions: any AppMenuActions) -> NSMenu {
        let menu = NSMenu(title: String(localized: "Edit"))
        menu.addItem(Self.item(String(localized: "Undo"), action: Selector(("undo:")), key: "z"))
        menu.addItem(Self.item(String(localized: "Redo"), action: Selector(("redo:")), key: "z", modifiers: [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Cut"), action: #selector(NSText.cut(_:)), key: "x"))
        menu.addItem(Self.item(String(localized: "Copy"), action: #selector(NSText.copy(_:)), key: "c"))
        menu.addItem(Self.item(String(localized: "Paste"), action: #selector(NSText.paste(_:)), key: "v"))
        menu.addItem(
            Self.item(
                String(localized: "Paste and Match Style"), action: #selector(NSTextView.pasteAsPlainText(_:)), key: "v",
                modifiers: [.command, .option, .shift]))
        menu.addItem(Self.item(String(localized: "Delete"), action: #selector(NSText.delete(_:)), key: ""))
        menu.addItem(Self.item(String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), key: "a"))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Find…"), action: #selector(AppMenuActions.find(_:)), key: "f", target: actions))
        menu.addItem(Self.item(String(localized: "Structured Query…"), action: #selector(AppMenuActions.queryNotes(_:)), key: "f", modifiers: [.command, .shift], target: actions))
        menu.addItem(Self.item(String(localized: "AI Query…"), action: #selector(AppMenuActions.queryAI(_:)), key: "i", modifiers: [.command, .shift], target: actions))
        return menu
    }

    /// Its items go to the text view with the focus, which checks those its selection has.
    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Format"))
        for format in TextFormat.allCases {
            let shortcut = Self.shortcut(of: format)
            let item = Self.item(format.displayName, action: #selector(MarkupTextView.toggleFormat(_:)), key: shortcut.key, modifiers: shortcut.modifiers)
            item.representedObject = format
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for kind in ListItemEdit.Kind.allCases {
            let item = Self.item(kind.displayName, action: #selector(MarkupTextView.toggleList(_:)), key: "l", modifiers: kind == .item ? [.command, .option] : [.command, .shift])
            item.representedObject = kind
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Link…"), action: #selector(MarkupTextView.insertLink(_:)), key: "l"))
        return menu
    }

    private static func shortcut(of format: TextFormat) -> (key: String, modifiers: NSEvent.ModifierFlags) {
        switch format {
            case .bold:
                return ("b", [.command])
            case .italic:
                return ("i", [.command])
            case .underline:
                return ("u", [.command])
            case .strikethrough:
                return ("x", [.command, .shift])
            case .code:
                return ("c", [.command, .shift])
        }
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "View"))
        menu.addItem(Self.item(String(localized: "Back"), action: #selector(MainWindowController.goBack(_:)), key: "["))
        menu.addItem(Self.item(String(localized: "Forward"), action: #selector(MainWindowController.goForward(_:)), key: "]"))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Show Sidebar"), action: #selector(MainWindowController.showOrHideSidebar(_:)), key: "b", modifiers: [.command, .shift]))
        menu.addItem(Self.item(String(localized: "Show Source"), action: #selector(MainWindowController.toggleSource(_:)), key: "."))
        return menu
    }

    private static func windowMenu(actions: any AppMenuActions) -> NSMenu {
        let menu = NSMenu(title: String(localized: "Window"))
        menu.addItem(Self.item(String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), key: "m"))
        menu.addItem(Self.item(String(localized: "Zoom"), action: #selector(NSWindow.performZoom(_:)), key: ""))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Show Next Tab"), action: #selector(MainWindowController.selectNextTab(_:)), key: "\t", modifiers: [.control]))
        menu.addItem(
            Self.item(
                String(localized: "Show Previous Tab"), action: #selector(MainWindowController.selectPreviousTab(_:)), key: "\t",
                modifiers: [.control, .shift]))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Notes"), action: #selector(AppMenuActions.showMainWindow(_:)), key: "0", target: actions))
        menu.addItem(.separator())
        menu.addItem(Self.item(String(localized: "Bring All to Front"), action: #selector(NSApplication.arrangeInFront(_:)), key: ""))
        return menu
    }

    private static func helpMenu(actions: any AppMenuActions) -> NSMenu {
        let menu = NSMenu(title: String(localized: "Help"))
        menu.addItem(Self.item(String(localized: "Internote Help"), action: #selector(AppMenuActions.showManual(_:)), key: "?", target: actions))
        menu.addItem(Self.item(String(localized: "Create Practice Note"), action: #selector(AppMenuActions.createPracticeNote(_:)), key: "", target: actions))
        return menu
    }

    private static func item(
        _ title: String, action: Selector, key: String, modifiers: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }
}
