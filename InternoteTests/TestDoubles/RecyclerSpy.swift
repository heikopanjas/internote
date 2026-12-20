import Foundation

@testable import Internote

/// Records what would go to the Trash and deletes it instead, so the folder watcher sees it leave.
@MainActor
final class RecyclerSpy: Recycling {
    private(set) var recycled: [URL] = []

    func recycle(_ urls: [URL]) async throws -> [URL: URL] {
        self.recycled += urls
        for url in urls {
            try FileManager.default.removeItem(at: url)
        }
        return [:]
    }
}
