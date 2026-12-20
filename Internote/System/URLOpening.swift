import Foundation

/// Opens URLs in their default apps. `NSWorkspace` is the live opener.
@MainActor
internal protocol URLOpening: AnyObject {
    @discardableResult
    func open(_ url: URL) -> Bool
}
