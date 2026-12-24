import Foundation

@testable import Internote

/// Records what would go to the Trash and deletes it instead, so the folder watcher sees it leave.
@MainActor
final class RecyclerSpy: Recycling {
    /// Thrown instead, as when a volume has no Trash.
    var error: (any Error)?
    private(set) var recycled: [URL] = []

    func recycle(_ urls: [URL]) async throws -> [URL: URL] {
        if let error = self.error {
            throw error
        }
        self.recycled += urls
        for url in urls {
            try FileManager.default.removeItem(at: url)
        }
        return [:]
    }
}
