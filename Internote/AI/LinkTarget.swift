import Foundation

/// What a link leads to, as far as the link itself says.
internal enum LinkTarget: Hashable, Sendable {
    case page(WebAddress)
    /// An `id:` or `file:` link, and the note it is in, where the path of a file starts.
    case note(String, from: URL?)
}
