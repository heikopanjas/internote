import AppKit
import Testing

@testable import Internote

@MainActor
struct SharingBadgeViewTests {
    let badge = SharingBadgeView()

    /// The badge drawn in a bitmap of two pixels a point.
    func bitmap() throws -> NSBitmapImageRep {
        self.badge.setFrameSize(SharingBadgeView.size)
        let size = SharingBadgeView.size
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        self.badge.cacheDisplay(in: self.badge.bounds, to: bitmap)
        return bitmap
    }

    /// The strongest sign of ink anywhere, and whether the edges are free of it, or the symbol would be cut off.
    func ink(in bitmap: NSBitmapImageRep) -> (strongest: CGFloat, touchesEdge: Bool) {
        var strongest: CGFloat = 0
        var touchesEdge = false
        for x in 0 ..< bitmap.pixelsWide {
            for y in 0 ..< bitmap.pixelsHigh {
                let alpha = bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0
                strongest = max(strongest, alpha)
                let isEdge = x == 0 || y == 0 || x == bitmap.pixelsWide - 1 || y == bitmap.pixelsHigh - 1
                touchesEdge = touchesEdge || (isEdge == true && alpha > 0.1)
            }
        }
        return (strongest, touchesEdge)
    }

    @Test func everySharingHasALockOfItsOwn() throws {
        #expect(NoteSharing.allCases.map(\.symbolName) == ["lock.open", "lock.open.trianglebadge.exclamationmark", "lock"])
        var images: Set<Data> = []
        for sharing in NoteSharing.allCases {
            self.badge.own = sharing
            let bitmap = try self.bitmap()
            #expect(self.ink(in: bitmap).touchesEdge == false)
            images.insert(try #require(bitmap.tiffRepresentation))
        }
        #expect(images.count == 3)
    }

    @Test func theSettingsSharingIsDimmer() throws {
        self.badge.standard = .private
        let standard = self.ink(in: try self.bitmap()).strongest
        self.badge.own = .private
        let own = self.ink(in: try self.bitmap()).strongest
        #expect(standard > 0.4)
        #expect(own > standard + 0.3)
    }

    @Test func itSaysWhatItShows() {
        #expect(self.badge.accessibilityLabel() == "Sharing")
        #expect(self.badge.toolTip == "Sharing: Protected by default")
        #expect(self.badge.titleOfSelectedItem == "Use Default (Protected)")
        self.badge.standard = .public
        #expect(self.badge.accessibilityValue() as? String == "Public by default")
        self.badge.own = .private
        #expect(self.badge.toolTip == "Sharing: Private")
        #expect(self.badge.titleOfSelectedItem == "Private")
        #expect(self.badge.itemArray.prefix(3).allSatisfy { $0.image != nil } == true)
        #expect(SharingBadgeView(coder: NSCoder()) == nil)
    }

    /// At the upper right, where neither a long title nor the chips reach it.
    @Test(arguments: [(24, 400), (200, 900)] as [(CGFloat, CGFloat)])
    func theTitleStaysClearOfIt(inset: CGFloat, width: CGFloat) {
        let header = NoteHeaderView(inset: inset, body: NSTextView())
        #expect(header.sharingBadge.isHidden == true)
        header.sharingDisplay = SharingDisplay(standard: .public, places: [.note])
        #expect(header.sharingBadge.isHidden == false)
        #expect(header.sharingBadge.standard == .public)
        header.titleView.textView.string = String(repeating: "Ein langer Titel ", count: 20)
        header.show([ShownMention(mention: Mention(kind: .tag, name: String(repeating: "x", count: 200)), isRemovable: true)])
        header.setFrameSize(NSSize(width: width, height: 300))
        header.layoutSubtreeIfNeeded()
        let frame = header.sharingBadge.frame
        #expect(frame.size == SharingBadgeView.size)
        #expect(frame.maxX == width - 12)
        #expect(header.titleView.textView.convert(header.titleView.textView.bounds, to: header).intersects(frame) == false)
        #expect(header.mentionBar.convert(header.mentionBar.bounds, to: header).intersects(frame) == false)
        // Without the lock the title has the room again.
        let narrow = header.titleView.textView.frame.width
        header.sharingDisplay.places = [.popup, .sidebar]
        #expect(header.sharingBadge.isHidden == true)
        #expect(header.titleView.textView.frame.width == width - 2 * inset)
        #expect(header.titleView.textView.frame.width >= narrow)
    }
}
