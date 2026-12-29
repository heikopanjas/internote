import AppKit
import Testing

@testable import Internote

/// Back and forward through the notes of the tabs.
@MainActor
struct NoteHistoryTests {
    static let long = "#+TITLE: Lang\n\n* Eins\nText\n" + (1 ... 200).map { "Zeile \($0) mit etwas Text\n\n" }.joined() + "* Zwei\nEnde\n* Drei\nGanz unten\n"

    let base: NoteTabsControllerTests
    let window: NSWindow
    var tabs: NoteTabsController {
        return self.base.tabs
    }

    init() throws {
        self.base = try NoteTabsControllerTests()
        self.window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        self.window.isReleasedWhenClosed = false
        self.window.contentView = self.base.tabs.view
    }

    func write(_ path: String, _ source: String) async throws -> URL {
        return try await self.base.write(path, source)
    }

    /// Opens notes one after the other in the active tab.
    func open(_ urls: URL...) async {
        for url in urls {
            await self.tabs.open(url).value
        }
    }

    func text(at line: Int?, in textView: NSTextView) throws -> String {
        let text = textView.string as NSString
        return text.substring(with: text.lineRange(for: NSRange(location: try #require(line), length: 0)))
    }

    @Test func backAndForwardGoThroughTheNotesOfATab() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        let third = try await self.write("c.org", "Drei\n")
        var possible: [Bool] = []
        var activated: [URL?] = []
        self.tabs.onHistoryChange = { possible = [$0, $1] }
        self.tabs.onActivate = { activated.append($0) }
        #expect(self.tabs.go(.back) == nil)
        self.tabs.newTab()
        #expect(self.tabs.go(.back) == nil)
        // An empty tab is no step.
        await self.open(first)
        #expect(possible == [false, false])
        await self.open(second, third)
        #expect(possible == [true, false])
        await self.tabs.go(.back)?.value
        #expect(self.tabs.activeEditor?.url == second)
        #expect(activated.last == second)
        #expect(possible == [true, true])
        await self.tabs.go(.back)?.value
        #expect(self.tabs.activeEditor?.url == first)
        #expect(possible == [false, true])
        await self.tabs.go(.forward)?.value
        await self.tabs.go(.forward)?.value
        #expect(self.tabs.activeEditor?.url == third)
        #expect(possible == [true, false])
        await self.tabs.go(.back)?.value
        await self.open(first)
        #expect(possible == [true, false])
        // Another tab has a history of its own.
        self.tabs.newTab()
        #expect(possible == [false, false])
        #expect(self.tabs.editors.count == 2)
        await self.tabs.closeAll()
        #expect(possible == [false, false])
    }

    @Test func aNoteComesBackWhereItWasLeft() async throws {
        let first = try await self.write("a.org", Self.long)
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first)
        let editor = try #require(self.tabs.activeEditor)
        self.window.layoutIfNeeded()
        let textView = editor.textView
        let text = textView.string as NSString
        textView.setSelectedRange(NSRange(location: text.range(of: "* Zwei").location, length: 0))
        #expect(textView.toggleFold(wholeSection: false) == true)
        let caret = text.range(of: "Zeile 100 ").location
        textView.setSelectedRange(NSRange(location: caret, length: 0))
        textView.scroll(to: ScrollPlace(line: text.range(of: "Zeile 95 ").location, part: 0.5))
        let top = try #require(textView.scrollPlace)
        #expect(try self.text(at: top.line, in: textView).hasPrefix("Zeile 95 ") == true)
        await self.open(second)
        #expect(textView.scrollPlace == nil)
        await self.tabs.go(.back)?.value
        #expect(editor.url == first)
        #expect(textView.selectedRange() == NSRange(location: caret, length: 0))
        #expect(textView.folds.shown.count == 1)
        #expect(textView.scrollPlace?.line == top.line)
        #expect(abs((textView.scrollPlace?.part ?? 0) - top.part) < 0.1)
        // The note is only read, so its file stays as it is.
        await self.base.library.saveAll()
        #expect(try String(contentsOf: first, encoding: .utf8) == Self.long)
        await self.tabs.closeAll()
    }

    /// The note got shorter meanwhile, in another app.
    @Test func aPlaceThatIsGoneIsTheEndOfTheText() async throws {
        let first = try await self.write("a.org", Self.long)
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first)
        self.window.layoutIfNeeded()
        let textView = try #require(self.tabs.activeEditor?.textView)
        let end = (textView.string as NSString).length
        textView.setSelectedRange(NSRange(location: end, length: 0))
        textView.scroll(to: ScrollPlace(line: (textView.string as NSString).range(of: "* Zwei").location))
        await self.open(second)
        _ = try await self.write("a.org", "Kurz\n")
        await self.tabs.go(.back)?.value
        #expect(textView.string == "Kurz\n")
        #expect(textView.selectedRange() == NSRange(location: 5, length: 0))
        await self.tabs.closeAll()
    }

    @Test func editsAreSavedBeforeTheNoteChanges() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first, second)
        let textView = try #require(self.tabs.activeEditor?.textView)
        textView.insertText("Neu ", replacementRange: NSRange(location: 0, length: 0))
        await self.tabs.go(.back)?.value
        #expect(await waitUntil { (try? String(contentsOf: second, encoding: .utf8))?.contains("Neu Zwei") == true })
        await self.tabs.go(.forward)?.value
        #expect(textView.string == "Neu Zwei\n")
        await self.tabs.closeAll()
    }

    /// The caret in the source is at the same text in the note.
    @Test func theSourceIsLeftAtItsPlaceInTheNote() async throws {
        let first = try await self.write("a.org", Self.long)
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first)
        self.window.layoutIfNeeded()
        let editor = try #require(self.tabs.activeEditor)
        editor.toggleSource()
        let source = editor.textView.string as NSString
        editor.textView.setSelectedRange(NSRange(location: source.range(of: "Zeile 50 ").location, length: 0))
        await self.open(second)
        await self.tabs.go(.back)?.value
        #expect(editor.isShowingSource == false)
        #expect(try self.text(at: editor.textView.selectedRange().location, in: editor.textView).hasPrefix("Zeile 50 ") == true)
        #expect(editor.textView.scrollPlace?.line == editor.textView.selectedRange().location)
        await self.tabs.closeAll()
    }

    /// Two steps at once: the note in between never shows, but keeps its place.
    @Test func quickStepsKeepEveryPlace() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei und mehr\n")
        let third = try await self.write("c.org", "Drei\n")
        await self.open(first, second)
        let textView = try #require(self.tabs.activeEditor?.textView)
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        await self.open(third)
        self.tabs.go(.back)
        await self.tabs.go(.back)?.value
        #expect(self.tabs.activeEditor?.url == first)
        await self.tabs.go(.forward)?.value
        #expect(self.tabs.activeEditor?.url == second)
        #expect(textView.selectedRange().location == 4)
        // A note that was never shown comes back at its start.
        self.tabs.open(first)
        await self.open(third)
        await self.tabs.go(.back)?.value
        #expect(self.tabs.activeEditor?.url == first)
        #expect(textView.selectedRange().location == 0)
        await self.tabs.closeAll()
    }

    @Test func aLinkToAnotherTabCanBeFollowedBack() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first)
        await self.tabs.open(second, inNewTab: true).value
        // Choosing a tab, or its note in the sidebar, is no step.
        await self.open(first)
        #expect(self.tabs.activeIndex == 0)
        #expect(self.tabs.go(.back) == nil)
        await self.tabs.open(second, isLink: true).value
        #expect(self.tabs.activeIndex == 1)
        await self.tabs.go(.back)?.value
        #expect(self.tabs.activeIndex == 0)
        #expect(self.tabs.openURLs == [first, second])
        await self.tabs.go(.forward)?.value
        #expect(self.tabs.activeIndex == 1)
        // When the first note has no tab anymore, it comes back in this one.
        await self.tabs.closeTab(at: 0).value
        await self.tabs.go(.back)?.value
        #expect(self.tabs.openURLs == [first])
        // A link to the note itself is no step.
        await self.tabs.open(first, isLink: true).value
        #expect(self.tabs.go(.back) == nil)
        await self.tabs.closeAll()
    }

    /// A link to a heading of the same note, there and back.
    @Test func partsOfANoteAreSteps() async throws {
        let source = Self.long + (1 ... 60).map { "Danach \($0)\n\n" }.joined()
        let first = try await self.write("a.org", source)
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first)
        self.window.layoutIfNeeded()
        let editor = try #require(self.tabs.activeEditor)
        let textView = editor.textView
        let place = (source as NSString).range(of: "* Zwei").location
        // Folded with the heading before it, and itself.
        textView.setSelectedRange(NSRange(location: 1, length: 0))
        #expect(textView.toggleFold(wholeSection: false) == true)
        await self.tabs.open(first, isLink: true, target: place).value
        let body = textView.string as NSString
        #expect(body.substring(from: textView.selectedRange().location).hasPrefix("Zwei") || body.substring(from: textView.selectedRange().location).hasPrefix("* Zwei"))
        #expect(textView.scrollPlace?.line == body.range(of: "* Zwei").location)
        await self.tabs.go(.back)?.value
        #expect(editor.url == first)
        #expect(textView.selectedRange().location < 10)
        #expect(textView.scrollPlace == nil)
        await self.tabs.go(.forward)?.value
        #expect(textView.scrollPlace?.line == body.range(of: "* Zwei").location)
        // Into a note that opens for it, and into its source.
        await self.open(second)
        await self.tabs.open(first, isLink: true, target: place).value
        #expect(textView.scrollPlace?.line == body.range(of: "* Zwei").location)
        editor.toggleSource()
        await self.tabs.open(first, isLink: true, target: place).value
        #expect(textView.selectedRange().location == place)
        await self.tabs.closeAll()
    }

    @Test func aFoldedHeadingOpensForALink() async throws {
        let first = try await self.write("a.org", "* Eins\na\n** Teil\nb\n* Zwei\nc\n")
        await self.open(first)
        self.window.layoutIfNeeded()
        let textView = try #require(self.tabs.activeEditor?.textView)
        textView.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(textView.toggleFold(wholeSection: true) == true)
        #expect(textView.folds.shown.count == 1)
        await self.tabs.open(first, isLink: true, target: 9).value
        #expect(textView.folds.isEmpty == true)
        // Its own text shows too.
        textView.setSelectedRange(NSRange(location: 12, length: 0))
        #expect(textView.toggleFold(wholeSection: false) == true)
        await self.tabs.open(first, isLink: true, target: 9).value
        #expect(textView.folds.isEmpty == true)
        await self.tabs.closeAll()
    }

    /// The other note is chosen before the first one is there.
    @Test func aPlaceInANoteThatIsLeftAgainIsForgotten() async throws {
        let first = try await self.write("a.org", "* Eins\n* Zwei\n")
        let second = try await self.write("b.org", "* Drei\n* Vier\n")
        let opening = self.tabs.open(first)
        let going = self.tabs.open(first, isLink: true, target: 7)
        await self.tabs.open(second).value
        await opening.value
        await going.value
        #expect(self.tabs.activeEditor?.url == second)
        #expect((self.tabs.activeEditor?.textView.selectedRange().location ?? 9) <= 2)
        await self.tabs.closeAll()
    }

    @Test func aDoubleClickLeavesNoStep() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        await self.open(first)
        self.tabs.activeEditor?.textView.setSelectedRange(NSRange(location: 3, length: 0))
        await self.open(second)
        await self.tabs.open(second, inNewTab: true).value
        #expect(self.tabs.go(.back) == nil)
        self.tabs.activate(0)
        #expect(self.tabs.go(.back) == nil)
        #expect(await waitUntil { self.tabs.editors[0].url == first })
        #expect(self.tabs.editors[0].textView.selectedRange().location == 3)
        await self.tabs.closeAll()
    }

    @Test func notesThatAreGoneAreNoSteps() async throws {
        let first = try await self.write("a.org", "Eins\n")
        let second = try await self.write("b.org", "Zwei\n")
        let third = try await self.write("c.org", "Drei\n")
        var possible: [Bool] = []
        self.tabs.onHistoryChange = { possible = [$0, $1] }
        await self.open(first, second, third)
        #expect(self.tabs.closeDeleted(second) == nil)
        await self.tabs.go(.back)?.value
        #expect(self.tabs.activeEditor?.url == first)
        self.tabs.handle(.removed(third))
        #expect(possible == [false, false])
        await self.tabs.closeAll()
    }
}
