/// Why a web page can't be read.
internal enum WebPageError: Error, Equatable, Sendable {
    case unreachable
    case status(Int)
    /// It leads on to where it may not be followed. Without an address that is nowhere to go at all, such as the user's network.
    case redirected(to: WebAddress?)
    case unsupportedType
    case noText

    /// The reason for the model, in English like everything it is told.
    internal var reason: String {
        switch self {
            case .unreachable:
                return "The website couldn't be reached through https."
            case .status(let status):
                return "The website answered with the HTTP status \(status) instead of the page."
            case .redirected:
                return "The page leads on to an address that Internote doesn't open."
            case .unsupportedType:
                return "This is no text. Internote reads only web pages, plain text, and JSON, for example no PDF files, images, or videos."
            case .noText:
                return "The page has no text without running its scripts, which Internote doesn't do."
        }
    }
}
