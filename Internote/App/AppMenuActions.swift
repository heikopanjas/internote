import Foundation

/// The menu actions that the app delegate handles.
@MainActor
@objc internal protocol AppMenuActions {
    func newNote(_ sender: Any?)
    func find(_ sender: Any?)
    func showMainWindow(_ sender: Any?)
    func showSettings(_ sender: Any?)
}
