import Testing

@testable import Internote

struct BrowsingHistoryTests {
    struct Page: Identifiable, Equatable {
        let id: String
        var line = 0
    }

    /// Walks `history` to its end in one direction and returns what it finds.
    func steps(_ direction: BrowsingHistory<Page>.Direction, of history: BrowsingHistory<Page>) -> [String] {
        var history = history
        var steps: [String] = []
        while let page = history.take(direction) {
            steps.append(page.id)
        }
        return steps
    }

    @Test func aNewHistoryLeadsNowhere() {
        var history = BrowsingHistory<Page>()
        #expect(history.canGo(.back) == false)
        #expect(history.canGo(.forward) == false)
        #expect(history.take(.back) == nil)
        #expect(BrowsingHistory<Page>.Direction.back.opposite == .forward)
        #expect(BrowsingHistory<Page>.Direction.forward.opposite == .back)
    }

    @Test func aNewStepDropsWhatWasAhead() {
        var history = BrowsingHistory<Page>()
        history.leave(Page(id: "a"))
        history.leave(Page(id: "b"))
        #expect(history.take(.back) == Page(id: "b"))
        history.add(Page(id: "c"), .forward)
        #expect(self.steps(.back, of: history) == ["a"])
        #expect(self.steps(.forward, of: history) == ["c"])
        history.leave(Page(id: "b"))
        #expect(self.steps(.back, of: history) == ["b", "a"])
        #expect(history.canGo(.forward) == false)
    }

    @Test func placesInTheSamePageAreSteps() {
        var history = BrowsingHistory<Page>()
        history.leave(Page(id: "a", line: 1))
        history.leave(Page(id: "a", line: 5))
        // The same place twice is one.
        history.leave(Page(id: "a", line: 5))
        #expect(self.steps(.back, of: history) == ["a", "a"])
        // From another tab only the latest place counts.
        history.leave(Page(id: "a", line: 9), isOnlyStep: true)
        #expect(history.take(.back) == Page(id: "a", line: 9))
        #expect(history.take(.back) == Page(id: "a", line: 1))
        #expect(history.canGo(.back) == false)
    }

    @Test func onlyTheLatestStepsAreKept() {
        var history = BrowsingHistory<Page>()
        for number in 1 ... BrowsingHistory<Page>.maximumCount + 5 {
            history.leave(Page(id: "\(number)"))
        }
        let steps = self.steps(.back, of: history)
        #expect(steps.count == 100)
        #expect(steps.first == "105")
        #expect(steps.last == "6")
    }

    @Test func pagesThatAreGoneLeaveNoStepThatShowsNothingNew() {
        var history = BrowsingHistory<Page>()
        for id in ["a", "x", "a", "b", "x"] {
            history.leave(Page(id: id))
        }
        history.add(Page(id: "c"), .forward)
        history.add(Page(id: "x"), .forward)
        history.forget("x", current: "b")
        #expect(self.steps(.back, of: history) == ["a"])
        #expect(self.steps(.forward, of: history) == ["c"])
        history.forget("c", current: nil)
        #expect(history.canGo(.forward) == false)
        // Steps within a page have nothing to do with another one that is gone.
        history.leave(Page(id: "p", line: 1))
        history.leave(Page(id: "p", line: 2))
        history.forget("x", current: "p")
        #expect(self.steps(.back, of: history) == ["p", "p", "a"])
    }
}
