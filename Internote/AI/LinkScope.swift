import Foundation

/// The links a model may ask for: those the user wrote, those in the notes it got, and those in what it has read since.
///
/// A text can hold instructions that try to make a model send away what it knows, inside an address made up for that. So an address
/// that isn't written anywhere is never opened.
internal struct LinkScope: Equatable, Sendable {
    /// Where a text comes from, which decides what its links may lead to.
    internal enum Origin: Equatable, Sendable {
        case message
        case note(URL?)
        /// Links on a web page never lead to notes.
        case page
    }

    private var pages: Set<WebAddress> = []
    /// Where each link to a note was found first.
    private var notes: [String: URL?] = [:]

    internal init(message: String, attachments: [AIAttachment]) {
        self.add(message, from: .message)
        for note in attachments {
            self.add(note.text, from: .note(note.url))
        }
    }

    internal var isEmpty: Bool {
        return self.pages.isEmpty == true && self.notes.isEmpty == true
    }

    /// What a link leads to; nil when it isn't one of these.
    internal func target(of link: String) -> LinkTarget? {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if let address = WebAddress(link) {
            return self.pages.contains(address) == true ? .page(address) : nil
        }
        return self.notes[link].map { .note(link, from: $0) }
    }

    /// Adds the links in a text.
    internal mutating func add(_ text: String, from origin: Origin) -> Void {
        for match in text.matches(of: /\[\[([^\[\]]+)\]/) {
            self.add(link: String(match.1), from: origin)
        }
        for match in text.matches(of: /https?:\/\/[^\s<>\[\]"]+/.ignoresCase()) {
            // Whether a sign at the end belongs to the address or to the sentence isn't known, so both count.
            var address = match.0
            self.add(link: String(address), from: origin)
            while let last = address.last, ".,;:!?'*/_=~)}”’»".contains(last) == true {
                address = address.dropLast()
                self.add(link: String(address), from: origin)
            }
        }
    }

    private mutating func add(link: String, from origin: Origin) -> Void {
        if let address = WebAddress(link) {
            self.pages.insert(address)
        }
        else if link.hasPrefix(NoteLinks.idPrefix) == true || link.hasPrefix(NoteLinks.filePrefix) == true, origin != .page, self.notes[link] == nil {
            guard case .note(let url) = origin else {
                self.notes[link] = .some(nil)
                return
            }
            self.notes[link] = .some(url)
        }
    }
}
