import AppKit
import Testing

@testable import Internote

@MainActor
struct MentionBarViewTests {
    static func tags(_ count: Int) -> [ShownMention] {
        return (0 ..< count).map { ShownMention(mention: Mention(kind: .tag, name: "schlagwort\($0)"), isRemovable: true) }
    }

    @Test func chipsFlowIntoRowsAndTheBarHidesWithoutAny() throws {
        let bar = MentionBarView(inset: 20)
        #expect(bar.isHidden == true)
        bar.show(Self.tags(8))
        #expect(bar.isHidden == false)
        #expect(Set(bar.chips.map(\.frame.minY)).count == 1)
        let oneRow = bar.intrinsicContentSize.height
        #expect(oneRow == 47)
        #expect(bar.chips.allSatisfy { $0.frame.height == ChipView.height(pointSize: ChipView.standardPointSize) })
        bar.setFrameSize(NSSize(width: 300, height: 100))
        #expect(Set(bar.chips.map(\.frame.minY)).count > 1)
        #expect(bar.chips.allSatisfy { $0.frame.minX >= 20 && $0.frame.maxX <= 280 })
        #expect(bar.intrinsicContentSize.height > oneRow)
        // A chip wider than the bar is cut.
        bar.setFrameSize(NSSize(width: 80, height: 100))
        #expect(bar.chips.allSatisfy { $0.frame.width <= 40 })
        let chips = bar.chips
        bar.show(Self.tags(8))
        #expect(bar.chips.first === chips.first)
        bar.show([])
        #expect(bar.isHidden == true)
        #expect(bar.subviews.isEmpty == true)
        #expect(MentionBarView(coder: NSCoder()) == nil)
        #expect(ChipBarView(coder: NSCoder()) == nil)
    }

    /// As in the popup for properties, whose text can have another size.
    @Test func theChipsFollowTheTextSize() throws {
        let bar = MentionBarView(inset: 0, padding: 0)
        bar.show(Self.tags(2))
        let height = bar.intrinsicContentSize.height
        bar.pointSize = 15
        #expect(bar.intrinsicContentSize.height == height + 3)
        #expect(bar.chips.map(\.label.font?.pointSize) == [15, 15])
        bar.layoutSubtreeIfNeeded()
        let label = try #require(bar.chips.first).label
        let baseline = label.convert(NSPoint(x: 0, y: label.firstBaselineOffsetFromTop), to: bar).y
        #expect(abs(bar.firstBaselineOffsetFromTop - baseline) <= 1)
        let chips = bar.chips
        bar.pointSize = 15
        #expect(bar.chips.first === chips.first)
    }

    @Test func onlyRemovableNamesHaveAButton() throws {
        let bar = MentionBarView(inset: 0)
        var removed: [Mention] = []
        bar.onRemove = { removed.append($0) }
        let home = ShownMention(mention: Mention(kind: .context, name: "Home"), isRemovable: true)
        bar.show([home, ShownMention(mention: Mention(kind: .context, name: "Alt"), isRemovable: false)])
        #expect(bar.chips.map(\.removeButton.isHidden) == [false, true])
        #expect(bar.chips.map(\.label.stringValue) == ["Home", "Alt"])
        #expect(bar.chips[0].toolTip == nil)
        #expect(bar.chips[1].toolTip == "Set in the note’s source")
        bar.chips[0].removeButton.performClick(nil)
        #expect(removed == [home.mention])
        // An underscore shows as a space; the name itself keeps it.
        bar.show([ShownMention(mention: Mention(kind: .tag, name: "non_vegan"), isRemovable: true)])
        #expect(bar.chips[0].label.stringValue == "non vegan")
        #expect(bar.chips[0].removeButton.image?.accessibilityDescription == "Remove non vegan")
        bar.chips[0].removeButton.performClick(nil)
        #expect(removed.last?.name == "non_vegan")
        #expect(ChipView(coder: NSCoder()) == nil)
    }

    @Test func drawsAPanelWithChips() throws {
        let bar = MentionBarView(inset: 10)
        bar.setFrameSize(NSSize(width: 200, height: 47))
        bar.show([ShownMention(mention: Mention(kind: .context, name: "Home"), isRemovable: true)])
        let image = try #require(bar.bitmapImageRepForCachingDisplay(in: bar.bounds))
        bar.cacheDisplay(in: bar.bounds, to: image)
        let scale = image.pixelsWide / 200
        #expect(image.colorAt(x: 100 * scale, y: 4 * scale) != image.colorAt(x: 14 * scale, y: 16 * scale))
    }

    @Test func namesAppearOnceContextsFirst() {
        let mentions = [
            ShownMention(mention: Mention(kind: .tag, name: "a"), isRemovable: false),
            ShownMention(mention: Mention(kind: .context, name: "Büro"), isRemovable: false),
            ShownMention(mention: Mention(kind: .context, name: "BÜRO"), isRemovable: true)
        ]
        #expect(ShownMention.unique(mentions) == [ShownMention(mention: Mention(kind: .context, name: "Büro"), isRemovable: true), mentions[0]])
    }
}
