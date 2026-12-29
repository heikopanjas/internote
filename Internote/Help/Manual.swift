import Foundation

/// The app's manual: org files in the app itself, one for each page. They never get into the notes folder, except the practice note when someone
/// asks for it.
internal struct Manual: Sendable {
    /// The page with the links to all others.
    internal static let contents = "index"
    /// Not a page, but the text of the practice note.
    internal static let practice = "practice"
    /// `Docs/Manual` in the repository.
    internal static let live = Manual(folder: Bundle.main.bundleURL.appending(path: "Contents/Resources/Manual"))

    internal let folder: URL

    /// Nil without such a page.
    internal func page(_ id: String) -> ManualPage? {
        let source = try? String(contentsOf: self.folder.appending(path: "\(id).org"), encoding: .utf8)
        return source.map { ManualPage(id: id, source: $0) }
    }

    /// The page a link such as `file:search.org` leads to. Only names of pages count, so no link leads out of the folder.
    internal static func page(ofLink destination: String) -> String? {
        return destination.wholeMatch(of: /file:([a-z\-]+)\.org/).map { String($0.output.1) }
    }
}
