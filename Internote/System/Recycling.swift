import Foundation

/// Moves files to the Trash. `NSWorkspace` is the live recycler.
@MainActor
internal protocol Recycling: AnyObject {
    func recycle(_ urls: [URL]) async throws -> [URL: URL]
}
