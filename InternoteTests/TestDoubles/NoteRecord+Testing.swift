import Foundation

@testable import Internote

extension NoteRecord {
    /// A record with defaults for everything a test doesn't care about.
    static func testing(
        path: String, title: String? = nil, contexts: [String] = [], modified: Int = 0, diskVersion: String = "v1", tags: [String] = [],
        isTrashed: Bool = false, sharing: NoteSharing? = nil, body: String = ""
    ) -> NoteRecord {
        return NoteRecord(
            path: path, id: nil, title: title ?? path, contexts: contexts, created: Date(timeIntervalSince1970: 0),
            modified: Date(timeIntervalSince1970: TimeInterval(modified)), diskVersion: diskVersion, tags: tags, isTrashed: isTrashed, sharing: sharing, body: body)
    }
}
