import Foundation

/// Reads links for a model during one question. Nothing is read or sent before the user allowed it: when asked, for a whole website, or by
/// marking a note as public.
@MainActor
internal final class LinkReader {
    /// The most links the user is asked about for one question.
    internal static let maximumLinks = 10
    /// The most characters of one web page, about 15,000 tokens.
    internal static let pageLimit = 50_000

    private enum Destination: Hashable {
        case page(WebAddress)
        case note(URL)
    }

    /// Asks whether a link may be read. Together with `trusted` and a note's own sharing this decides it, for every kind of link.
    internal var allows: (LinkRequest) async -> Bool = { _ in false }
    /// The websites the user always allows. Any page there may be read, also one whose address the model knows or worked out by itself.
    internal var trusted: () -> [WebDomain] = { [] }
    /// Called when a link is allowed, before it is read.
    internal var onReading: (LinkRequest) -> Void = { _ in }
    internal var onReport: (LinkReport) -> Void = { _ in }
    /// Finds notes in the library that is open now, with the sharing that counts now; nil while there is none.
    private let notes: () -> AttachmentCollector?
    private let pages: WebPageReader
    private let attached: Set<URL>
    private var scope: LinkScope
    private var count = 0
    /// What was asked for already.
    private var known: Set<Destination> = []
    /// The most characters that may still be read.
    private var room: Int

    internal init(query: AIQuery, notes: @autoclosure @escaping () -> AttachmentCollector?, pages: WebPageReader) {
        self.notes = notes
        self.pages = pages
        self.room = notes()?.limit ?? 0
        // Of a note with only its selection attached the rest may still be asked for.
        self.attached = Set(query.attachments.filter { $0.isExcerpt == false }.compactMap(\.url?.standardizedFileURL))
        self.scope = LinkScope(message: query.message, attachments: query.attachments)
    }

    internal func read(_ call: LinkCall) async -> LinkResult {
        guard let link = call.link else {
            return Self.failure("Call \(LinkTool.name) with the parameter \(LinkTool.parameter).")
        }
        switch self.scope.target(of: link) {
            case .page(let address):
                return await self.readPage(at: address)
            case .note(let destination, let origin):
                guard let notes = self.notes() else {
                    return Self.failure("This link leads to no note.")
                }
                switch await NoteLinks(library: notes.library).currentTarget(of: destination, from: origin) {
                    case .note(let url, _), .partMissing(let url, _):
                        return await self.readNote(at: url.standardizedFileURL)
                    case .ambiguous:
                        return Self.failure("Several notes have this ID, so nobody knows which one is meant. Answer without it, and say so.")
                    case .missing, .external:
                        return Self.failure("This link leads to no note.")
                }
            case nil:
                if let address = WebAddress(link), self.isTrusted(address) == true {
                    return await self.readPage(at: address)
                }
                return Self.failure("This address is written neither in the message, nor in a note, nor in anything you have read, so it isn't opened.")
        }
    }

    private static func failure(_ reason: String) -> LinkResult {
        return LinkResult(text: reason, isError: true)
    }

    private func isTrusted(_ address: WebAddress) -> Bool {
        return self.trusted().contains { $0.covers(address) }
    }

    private func readPage(at address: WebAddress) async -> LinkResult {
        // A trusted page is only followed on trusted websites: any other one could learn something from an address the model made up.
        let websites = self.isTrusted(address) == true ? self.trusted() : nil
        if let refusal = self.refusal(of: .page(address)) {
            return refusal
        }
        if websites == nil {
            guard await self.allows(.page(address)) == true else {
                return self.refused(.page(address))
            }
        }
        self.onReading(.page(address))
        do {
            return self.result(for: try await self.pages.page(at: address, within: websites, limit: self.pageRoom), at: address)
        }
        catch .redirected(to: let target?) where websites != nil {
            return await self.readPage(leadingTo: target)
        }
        catch {
            return self.failed(error, at: address)
        }
    }

    /// Asks about another website before it is contacted, with the whole address a trusted one leads to.
    private func readPage(leadingTo address: WebAddress) async -> LinkResult {
        guard await self.allows(.page(address)) == true else {
            return self.refused(.page(address))
        }
        self.onReading(.page(address))
        do {
            return self.result(for: try await self.pages.page(at: address, limit: self.pageRoom), at: address)
        }
        catch {
            return self.failed(error, at: address)
        }
    }

    private var pageRoom: Int {
        return min(Self.pageLimit, self.room)
    }

    private func result(for page: WebPage, at address: WebAddress) -> LinkResult {
        self.room -= page.text.count
        self.scope.add(page.text, from: .page)
        self.onReport(LinkReport(request: .page(address), outcome: page.isShortened == true ? .shortened : .read))
        let source = AIAttachment.source(of: "page", [("address", page.address.url.absoluteString), ("title", page.title)], text: page.text)
        return LinkResult(text: page.isShortened == true ? "\(source)\n\nThis is only the beginning of the page. The rest can't be read." : source)
    }

    private func failed(_ error: WebPageError, at address: WebAddress) -> LinkResult {
        self.onReport(LinkReport(request: .page(address), outcome: .failed))
        return Self.failure(error.reason)
    }

    /// Reads a note, after a question unless the note itself says that it is public.
    ///
    /// It is read before the user is asked, but stays here until they agree, and then it is read again: it goes to the model only as the user
    /// agreed to it. When it changed meanwhile, everything is decided anew.
    private func readNote(at url: URL) async -> LinkResult {
        guard self.attached.contains(url) == false else {
            return LinkResult(text: "This note is attached to the message.")
        }
        var agreed: AttachmentCollector.Found?
        while let found = await self.notes()?.note(at: url), found.isDeleted == false {
            let note = found.note
            let request = LinkRequest.note(note.title)
            guard note.sharing != .private, found.isUnsettled == false else {
                let isPrivate = note.sharing == .private
                if self.known.insert(.note(url)).inserted == true || agreed != nil {
                    self.onReport(LinkReport(request: request, outcome: isPrivate == true ? .withheld : .failed))
                }
                return Self.failure("This note \(isPrivate == true ? "is private" : "is changing at the moment"). Answer without it, and say that you couldn't read it.")
            }
            if found == agreed {
                self.onReading(request)
                self.room -= note.text.count
                self.scope.add(note.text, from: .note(url))
                self.onReport(LinkReport(request: request, outcome: .read))
                return LinkResult(text: note.source)
            }
            if let refusal = self.refusal(of: .note(url), size: note.text.count, isAskedAgain: agreed != nil) {
                return refusal
            }
            // Only what the note itself says replaces the question, not the setting for all the others.
            if found.isMarkedPublic == false {
                guard await self.allows(request) == true else {
                    return self.refused(request)
                }
            }
            agreed = found
        }
        return Self.failure("This note is deleted or can't be read.")
    }

    /// The reason to refuse a link without asking the user, if there is one. Otherwise it counts as asked for.
    private func refusal(of destination: Destination, size: Int = 1, isAskedAgain: Bool = false) -> LinkResult? {
        guard isAskedAgain == true || self.known.contains(destination) == false else {
            return Self.failure("You asked for this link before. See what you got then.")
        }
        guard self.count < Self.maximumLinks else {
            return Self.failure("No more links can be read for this question. Answer with what you have.")
        }
        guard size <= self.room else {
            return Self.failure("This is more than can still be read for this question. Answer with what you have.")
        }
        self.known.insert(destination)
        self.count += 1
        return nil
    }

    private func refused(_ request: LinkRequest) -> LinkResult {
        self.onReport(LinkReport(request: request, outcome: .refused))
        return Self.failure("The user didn't allow this link to be read. Answer without it, and say that you couldn't read it.")
    }
}
