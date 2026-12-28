/// A web page as a model gets it.
internal struct WebPage: Equatable, Sendable {
    /// Where it is, which a redirect may have changed.
    internal let address: WebAddress
    internal let title: String
    /// Its text in org-like format, with the addresses of its links.
    internal let text: String
    /// Whether the page goes on after the text.
    internal let isShortened: Bool
}
