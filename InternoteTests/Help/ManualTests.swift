import AppKit
import Testing

@testable import Internote

/// The manual as it ships in the app.
@MainActor
struct ManualTests {
    nonisolated static let ids = ((try? FileManager.default.contentsOfDirectory(at: Manual.live.folder, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.pathExtension == "org" }.map { $0.deletingPathExtension().lastPathComponent }.filter { $0 != Manual.practice }.sorted()

    /// The destinations of the links on a page, as the window gets them.
    func links(on page: ManualPage) -> [String] {
        let text = NoteStyler(settings: .standard).styled(page.body)
        var links: [String] = []
        text.enumerateAttribute(.link, in: NSRange(location: 0, length: text.length)) { value, _, _ in
            if let value = value {
                links.append(NoteStyler.destination(of: value))
            }
        }
        return links.filter { $0 != NoteStyler.checkboxLink }
    }

    @Test func pagesComeFromTheirFiles() throws {
        let folder = try TemporaryFolder()
        try Data("#+TITLE: Search\n#+LANGUAGE: en\n\n* Words\nText\n".utf8).write(to: folder.url.appending(path: "search.org"))
        try Data("Text\n".utf8).write(to: folder.url.appending(path: "plain.org"))
        let manual = Manual(folder: folder.url)
        let page = try #require(manual.page("search"))
        #expect(page.id == "search")
        #expect(page.title == "Search")
        #expect(page.body == "* Words\nText\n")
        #expect(manual.page("plain")?.title == "plain")
        #expect(manual.page("missing") == nil)
    }

    @Test(arguments: [
        ("file:search.org", "search"), ("file:ai-queries.org", "ai-queries"), ("file:../search.org", nil), ("file:/etc/search.org", nil), ("file:search.txt", nil),
        ("https://orgmode.org", nil), ("id:search", nil)
    ])
    func onlyNamesOfPagesLeadToPages(destination: String, page: String?) {
        #expect(Manual.page(ofLink: destination) == page)
    }

    @Test(arguments: Self.ids)
    func everyPageHasATitleAndLinksThatWork(id: String) throws {
        let page = try #require(Manual.live.page(id))
        #expect(page.title != id)
        #expect(page.body.isEmpty == false)
        for link in self.links(on: page) {
            // Examples of links are in source blocks, which have none.
            #expect(Manual.page(ofLink: link).flatMap(Manual.live.page) != nil, "\(link)")
        }
    }

    @Test func everyPageCanBeReachedFromTheContents() throws {
        var reached: Set<String> = [Manual.contents]
        for link in self.links(on: try #require(Manual.live.page(Manual.contents))) {
            reached.formUnion([Manual.page(ofLink: link)].compactMap(\.self))
        }
        #expect(reached.sorted() == Self.ids)
        #expect(Self.ids.count >= 14)
    }

    /// Every shortcut of the menus is on its page, so a new one can't be forgotten.
    @Test func everyShortcutOfTheMenusIsInTheManual() throws {
        let host = MenuHostSpy()
        MainMenu.install(in: host, actions: MenuActionsSpy())
        let page = try #require(Manual.live.page("shortcuts")).body
        let items = (host.mainMenu?.items ?? []).flatMap { $0.submenu?.items ?? [] }.filter { $0.keyEquivalent.isEmpty == false }
        #expect(items.count > 30)
        for item in items {
            let signs: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            let modifiers = signs.filter { item.keyEquivalentModifierMask.contains($0.0) == true }.map(\.1).joined()
            let shortcut = "=\(modifiers)\(item.keyEquivalent == "\t" ? "⇥" : item.keyEquivalent.uppercased())="
            #expect(page.contains(shortcut) == true, "\(item.title) \(shortcut)")
        }
    }

    /// Text in a table that org doesn't read as one shows its bars. Those of examples stay.
    @Test(arguments: Self.ids)
    func everyTableIsDrawn(id: String) throws {
        let body = try #require(Manual.live.page(id)).body
        let text = NoteStyler(settings: .standard).styled(body)
        var isInExample = false
        (body as NSString).enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byLines) { line, range, _, _ in
            isInExample = line?.hasPrefix("#+BEGIN") == true || isInExample == true && line?.hasPrefix("#+END") == false
            if line?.hasPrefix("|") == true, isInExample == false {
                #expect(text.attribute(NoteStyler.tableAttribute, at: range.location, effectiveRange: nil) != nil)
            }
        }
    }
}
