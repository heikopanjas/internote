import AppKit

@testable import Internote

/// The parts of the list, under the names they had when they were the controller's own.
extension QueryController {
    var tableView: NSTableView {
        return self.list.tableView
    }
    var statusLabel: NSTextField {
        return self.list.statusLabel
    }
    var keysLabel: NSTextField {
        return self.list.keysLabel
    }
    var announce: @MainActor (String) -> Void {
        get {
            return self.list.announce
        }
        set {
            self.list.announce = newValue
        }
    }
    var clickedRow: (NSTableView) -> Int {
        get {
            return self.list.clickedRow
        }
        set {
            self.list.clickedRow = newValue
        }
    }

    func clicked(_ sender: Any?) {
        self.list.clicked(sender)
    }
}
