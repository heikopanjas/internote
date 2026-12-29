import AppKit
import Testing

@testable import Internote

@MainActor
struct SharingBadgeViewTests {
    let badge = SharingBadgeView()

    /// The badge drawn in a bitmap of two pixels a point.
    func bitmap() throws -> NSBitmapImageRep {
        let size = self.badge.intrinsicContentSize
        self.badge.setFrameSize(size)
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        self.badge.cacheDisplay(in: self.badge.bounds, to: bitmap)
        return bitmap
    }

    /// The strongest sign of ink in some columns.
    func ink(in bitmap: NSBitmapImageRep, columns: Range<Int>) -> CGFloat {
        return columns.flatMap { x in (0 ..< bitmap.pixelsHigh).map { bitmap.colorAt(x: x, y: $0)?.alphaComponent ?? 0 } }.max() ?? 0
    }

    @Test func itShowsALockAndAWord() throws {
        var images: Set<Data> = []
        for sharing in NoteSharing.allCases {
            self.badge.own = sharing
            let bitmap = try self.bitmap()
            #expect(self.ink(in: bitmap, columns: 0 ..< 16) > 0.4)
            #expect(self.ink(in: bitmap, columns: bitmap.pixelsWide / 2 ..< bitmap.pixelsWide) > 0.4)
            images.insert(try #require(bitmap.tiffRepresentation))
        }
        #expect(images.count == 3)
    }

    @Test func theSettingsSharingIsDimmer() throws {
        self.badge.standard = .private
        let standard = try self.bitmap()
        self.badge.own = .private
        let own = try self.bitmap()
        #expect(self.ink(in: standard, columns: 0 ..< standard.pixelsWide) > 0.2)
        #expect(self.ink(in: own, columns: 0 ..< own.pixelsWide) > self.ink(in: standard, columns: 0 ..< standard.pixelsWide) + 0.15)
    }

    @Test func itSaysWhatItShows() {
        #expect(self.badge.accessibilityLabel() == "Sharing")
        #expect(self.badge.toolTip == "Sharing: Protected by default")
        #expect(self.badge.refusesFirstResponder == true)
        var refreshes = 0
        self.badge.onRefresh = { refreshes += 1 }
        self.badge.standard = .public
        #expect(self.badge.accessibilityValue() as? String == "Public by default")
        self.badge.own = .private
        #expect(self.badge.toolTip == "Sharing: Private")
        #expect(self.badge.titleOfSelectedItem == "Private")
        #expect(refreshes == 2)
        #expect(SharingBadgeView(coder: NSCoder()) == nil)
    }

    @Test func theHeaderShowsItIfChosen() {
        let header = NoteHeaderView(inset: 20, body: NSTextView())
        header.propertyLine.note = { NoteProperties(file: nil, sharing: nil, mentions: [], isEditable: true, created: nil, text: "") }
        #expect(header.sharingBadge.isHiddenOrHasHiddenAncestor == true)
        header.propertiesDisplay = PropertiesDisplay(standardSharing: .public, places: [.sharing: .header])
        #expect(header.sharingBadge.isHiddenOrHasHiddenAncestor == false)
        #expect(header.sharingBadge.standard == .public)
        header.propertiesDisplay[.sharing] = .popup
        #expect(header.sharingBadge.isHiddenOrHasHiddenAncestor == true)
    }
}
