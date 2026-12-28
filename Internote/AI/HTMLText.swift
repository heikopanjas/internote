import Foundation
import libxml2

/// The readable text of a web page, in org-like format: headings with stars, lists with hyphens, and links with their addresses.
///
/// The system's libxml2 reads HTML as it is found on the web. Nothing is loaded and no script runs.
internal struct HTMLText {
    private typealias Node = UnsafeMutablePointer<xmlNode>

    /// The parts of a page the text is taken from.
    private struct Parts {
        var title: Node?
        var base: Node?
        /// Where the text is, the best place first.
        var main: Node?
        var articles: [Node] = []
        var body: Node?
    }

    /// Elements that hold no text for readers, or only the way around the site, whose links come first.
    private static let skipped: Set<String> = [
        "head", "script", "style", "noscript", "template", "svg", "canvas", "iframe", "object", "nav", "footer", "aside", "button", "select", "input", "textarea"
    ]
    private static let headingLevels = ["h1": 1, "h2": 2, "h3": 3, "h4": 4, "h5": 5, "h6": 6]
    private static let paragraphs: Set<String> = ["p", "ul", "ol", "dl", "table", "pre", "blockquote", "figure", "section", "article"]
    private static let lines: Set<String> = ["br", "div", "tr", "dt", "dd", "header", "main", "body", "figcaption", "details", "summary", "form", "hr"]

    /// The most links kept of a page's navigation.
    private static let navigationLimit = 50

    internal private(set) var title = ""
    internal private(set) var text = ""

    /// - Parameters:
    ///   - data: The page as it came. One that was cut off is read as far as it goes.
    ///   - encoding: What the server says it is written in.
    ///   - address: The page's own address, where its links start.
    internal init(_ data: Data, encoding: String?, address: WebAddress) {
        // Without any word on it, the page itself may say what it is written in, but most are in UTF-8 anyway.
        let encoding = encoding ?? (String(bytes: data, encoding: .utf8) == nil ? nil : "utf-8")
        let options = Int32(HTML_PARSE_RECOVER.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue | HTML_PARSE_NONET.rawValue)
        let document = data.withUnsafeBytes { bytes in
            return htmlReadMemory(bytes.baseAddress?.assumingMemoryBound(to: CChar.self), Int32(bytes.count), nil, encoding, options)
        }
        guard let document = document else {
            return
        }
        defer { xmlFreeDoc(document) }
        let root = xmlDocGetRootElement(document)
        let parts = Self.parts(below: root)
        let base = Self.attribute("href", of: parts.base).flatMap { URL(string: $0, relativeTo: address.url) } ?? address.url
        self.title = Self.words(below: parts.title)
        // Several articles are a list of them, with none that is the page's own.
        for place in [parts.main, parts.articles.count == 1 ? parts.articles.first : nil, parts.body] where self.text.isEmpty == true {
            self.text = Self.text(below: place, base: base, address: address)
        }
    }

    // MARK: - Finding

    /// Visits a node and all below it without recursion, since a page may be nested as deeply as it likes.
    ///
    /// `enter` says whether to go on below the node; `leave` is called after everything below it, also when that was skipped.
    private static func visit(_ root: Node?, enter: (Node) -> Bool, leave: (Node) -> Void = { _ in }) -> Void {
        var next = root
        while let node = next {
            if enter(node) == true, let child = node.pointee.children {
                next = child
                continue
            }
            var done = node
            leave(done)
            while done != root, done.pointee.next == nil, let parent = done.pointee.parent {
                done = parent
                leave(done)
            }
            next = done == root ? nil : done.pointee.next
        }
    }

    private static func parts(below root: Node?) -> Parts {
        var parts = Parts()
        Self.visit(root) { node in
            switch Self.name(of: node) {
                case "title":
                    // Drawings have titles too.
                    parts.title = parts.title ?? node
                case "base":
                    parts.base = parts.base ?? node
                case "main":
                    parts.main = parts.main ?? node
                case "article":
                    parts.articles.append(node)
                case "body":
                    parts.body = node
                case _ where Self.attribute("role", of: node) == "main":
                    parts.main = parts.main ?? node
                default:
                    break
            }
            return true
        }
        return parts
    }

    /// An element's name in lowercase; empty for texts, comments, and others.
    private static func name(of node: Node) -> String {
        return node.pointee.type == XML_ELEMENT_NODE ? String(cString: node.pointee.name).lowercased() : ""
    }

    private static func attribute(_ name: String, of node: Node?) -> String? {
        guard let node = node, node.pointee.type == XML_ELEMENT_NODE, let value = xmlGetProp(node, name) else {
            return nil
        }
        // Swift can't use `xmlFree`, a variable; libxml2 takes its memory from `malloc` as long as nobody changes that.
        defer { free(value) }
        return String(cString: value)
    }

    private static func content(of node: Node) -> String {
        guard node.pointee.type == XML_TEXT_NODE || node.pointee.type == XML_CDATA_SECTION_NODE, let content = node.pointee.content else {
            return ""
        }
        return String(cString: content)
    }

    /// The text below a node on one line.
    private static func words(below root: Node?) -> String {
        var text = ""
        Self.visit(root) { node in
            text += Self.content(of: node)
            return true
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: - Writing

    private static func text(below root: Node?, base: URL, address: WebAddress) -> String {
        var writer = HTMLTextWriter()
        var navigation: [Node] = []
        Self.visit(root) { node in
            let name = Self.name(of: node)
            guard Self.skipped.contains(name) == false, Self.isHidden(node) == false else {
                navigation += name == "nav" ? [node] : []
                return false
            }
            if let level = Self.headingLevels[name] {
                writer.startHeading(level: level)
                return true
            }
            switch name {
                case "":
                    writer.write(Self.content(of: node))
                case "li":
                    writer.startItem()
                case "ul", "ol":
                    writer.startList()
                case "pre":
                    writer.startPreformatted()
                case "td", "th":
                    writer.startCell()
                case "a":
                    // A place on the same page is no address of its own.
                    let target = Self.target(of: node, base: base)
                    writer.startLink(to: target == address ? nil : target)
                case _ where Self.paragraphs.contains(name) == true:
                    writer.startParagraph()
                case _ where Self.lines.contains(name) == true:
                    writer.startLine()
                default:
                    break
            }
            return true
        } leave: { node in
            let name = Self.name(of: node)
            guard Self.skipped.contains(name) == false, Self.isHidden(node) == false else {
                return
            }
            switch name {
                case "ul", "ol":
                    writer.endList()
                case "pre":
                    writer.endPreformatted()
                case "a":
                    writer.endLink()
                case _ where name == "li" || Self.headingLevels[name] != nil:
                    writer.endMarked()
                case _ where Self.paragraphs.contains(name) == true:
                    writer.startParagraph()
                case _ where Self.lines.contains(name) == true:
                    writer.startLine()
                default:
                    break
            }
        }
        let text = writer.text.trimmingCharacters(in: .whitespacesAndNewlines)
        // In front, since the end of a long page is cut.
        return text.isEmpty == true ? "" : Self.links(in: navigation, base: base, address: address) + text
    }

    /// The links of the navigation next to a page's text, such as the tabs of a project on GitHub: often they lead to what a question is about.
    private static func links(in navigation: [Node], base: URL, address: WebAddress) -> String {
        var writer = HTMLTextWriter()
        var known: Set<WebAddress> = [address]
        writer.write("Navigation:")
        for part in navigation {
            Self.visit(part) { node in
                guard Self.isHidden(node) == false else {
                    return false
                }
                if Self.name(of: node) == "a", known.count <= Self.navigationLimit, let target = Self.target(of: node, base: base), known.insert(target).inserted == true {
                    writer.startItem()
                    writer.startLink(to: target)
                    writer.write(Self.words(below: node))
                    writer.endLink()
                }
                return true
            }
        }
        return known.count == 1 ? "" : writer.text + "\n\n"
    }

    private static func target(of link: Node, base: URL) -> WebAddress? {
        return Self.attribute("href", of: link).flatMap { URL(string: $0, relativeTo: base) }.flatMap { WebAddress(url: $0.absoluteURL) }
    }

    /// What readers don't see isn't given to a model either: hidden text is where a page would put instructions for one.
    private static func isHidden(_ node: Node) -> Bool {
        return Self.attribute("hidden", of: node) != nil || Self.attribute("aria-hidden", of: node) == "true"
    }
}
