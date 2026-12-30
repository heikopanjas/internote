import AppKit
import Testing

@testable import Internote

/// The rows of the settings and of the popup for properties: labels beside controls that are higher than they are. AppKit only logs constraints that
/// contradict each other and breaks one, so what is in its place is measured here, and `Scripts/layout-gate.sh` counts the rest.
@MainActor
struct GridLayoutTests {
    static func grids(in view: NSView) -> [NSGridView] {
        return (view as? NSGridView).map { [$0] } ?? view.subviews.flatMap(Self.grids)
    }

    /// Checks every row that shows: nothing is stretched or squeezed, and the label stands level with its control.
    func check(_ grid: NSGridView, _ name: String) {
        grid.window?.layoutIfNeeded()
        for index in 0 ..< grid.numberOfRows where grid.row(at: index).isHidden == false && grid.isHidden == false {
            let row = grid.row(at: index)
            let views = (0 ..< row.numberOfCells).compactMap { row.cell(at: $0).contentView }.filter { $0 !== NSGridCell.emptyContentView && $0.isHidden == false }
            // Some have a height of their own, such as a label with room for two lines.
            for view in views
            where view.intrinsicContentSize.height > 0 && view.constraints.contains(where: { type(of: $0) == NSLayoutConstraint.self && $0.firstAttribute == .height }) == false {
                let height = view.alignmentRect(forFrame: view.frame).height
                #expect(abs(height - view.intrinsicContentSize.height) < 1, "\(name), row \(index): \(type(of: view)) is \(height) high")
            }
            guard views.count == 2, let label = views[0] as? NSTextField, let control = views[1] as? NSControl else {
                continue
            }
            let middles = [label, control].map { grid.convert($0.alignmentRect(forFrame: $0.frame), from: $0.superview).midY }
            #expect(abs(middles[0] - middles[1]) <= 2, "\(name), \(label.stringValue)")
        }
    }

    @Test func settingsStandLevel() throws {
        let test = try TestEnvironment()
        let delegate = AppDelegate(environment: test.environment)
        let settings = delegate.settingsWindow
        defer { settings.window.close() }
        for pane in settings.panes {
            settings.show(pane)
            let grids = Self.grids(in: pane.view)
            #expect(grids.isEmpty == false, "\(pane.paneTitle)")
            for grid in grids {
                self.check(grid, pane.paneTitle)
                // Rows come and go, such as one with an error.
                let last = grid.row(at: grid.numberOfRows - 1)
                let isHidden = last.isHidden
                last.isHidden = isHidden == false
                self.check(grid, pane.paneTitle)
                last.isHidden = isHidden
                self.check(grid, pane.paneTitle)
            }
        }
    }

    /// The one row that comes and goes while the window is open.
    @Test func anErrorAboutTheFolderMakesRoomForItself() throws {
        let test = try TestEnvironment()
        let general = test.makeGeneralSettings()
        let settings = SettingsWindowController(panes: [general], application: test.application)
        defer { settings.window.close() }
        settings.show(general)
        settings.window.layoutIfNeeded()
        let grid = try #require(Self.grids(in: general.view).first)
        let height = settings.window.frame.height
        general.useFolder(test.folders.url.appending(path: "missing"))
        #expect(general.folderErrorLabel.isHidden == false)
        self.check(grid, "General with an error")
        #expect(settings.window.frame.height > height)
        general.useFolder(try test.folders.makeFolder("Notes"))
        #expect(general.folderErrorLabel.isHidden == true)
        self.check(grid, "General after an error")
        #expect(settings.window.frame.height == height)
    }

    @Test(arguments: [11.0, 13.0, 15.0])
    func propertiesStandLevel(size: Double) async throws {
        let controller = PropertiesController()
        let window = NSWindow(contentRect: NSRect(x: 50, y: 100, width: 700, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let button = NSView(frame: NSRect(x: 100, y: 460, width: 28, height: 28))
        window.contentView?.addSubview(button)
        defer {
            controller.close()
            window.orderOut(nil)
        }
        controller.font = { NSFont.systemFont(ofSize: size) }
        controller.propertiesDisplay[.mentions] = .popup
        // The chips have none, one, and several rows.
        for count in [0, 2, 12] {
            controller.properties = {
                let mentions = (0 ..< count).map { ShownMention(mention: Mention(kind: .context, name: "Projekt_\($0)"), isRemovable: true) }
                let file = NoteProperties.File(url: URL(filePath: "/nowhere/a.org"), path: "a.org")
                return NoteProperties(file: file, sharing: .private, mentions: mentions, isEditable: true, created: nil, text: "Milch")
            }
            controller.show(over: window, under: button)
            await controller.loadTask?.value
            let grid = try #require(Self.grids(in: controller.panel.content).first)
            self.check(grid, "\(size), \(count) mentions")
            // The name of the chips is beside the first row of them.
            let name = grid.cell(for: controller.mentionBar)?.row?.cell(at: 0).contentView
            if count > 0, let name = name, let chip = controller.mentionBar.chips.first {
                let middles = [name, chip].map { grid.convert($0.bounds, from: $0).midY }
                #expect(abs(middles[0] - middles[1]) <= 2)
            }
        }
    }
}
