import AppKit
import IntertextCore
import Testing

@testable import Internote

@MainActor
struct ListMarkerStyleTests {
    @Test(arguments: [
        (BulletStyle.bullet, ["•", "•", "•", "•"]), (.circle, ["◦", "◦", "◦", "◦"]), (.square, ["▪", "▪", "▪", "▪"]), (.triangle, ["‣", "‣", "‣", "‣"]),
        (.dash, ["–", "–", "–", "–"]), (.byLevel, ["•", "◦", "▪", "•"]), (.asTyped, [nil, nil, nil, nil])
    ])
    func bulletsByLevel(style: BulletStyle, expected: [String?]) {
        #expect((1 ... 4).map(style.character(depth:)) == expected)
        #expect(style.displayName.isEmpty == false)
    }

    @Test(arguments: CheckboxStyle.allCases)
    func everyCheckboxHasAPictureInEveryState(style: CheckboxStyle) throws {
        #expect(style.displayName.isEmpty == false)
        guard let shape = style.symbolName else {
            #expect(style == .asTyped)
            return
        }
        let open = try #require(ListMarker.image(shape: shape, mark: ListMarker.mark(.unchecked), size: 15))
        for state in [CheckboxState.checked, .partial] {
            // As large as the open one, or the text would move with every tick.
            let image = try #require(ListMarker.image(shape: shape, mark: ListMarker.mark(state), size: 15))
            #expect(image.size == open.size)
            #expect(image.tiffRepresentation != open.tiffRepresentation)
        }
    }

    @Test func checkboxSizesGrow() {
        #expect(CheckboxSize.allCases.map(\.displayName) == ["Small", "Medium", "Large"])
        let heights = CheckboxSize.allCases.map { ListMarker.image(shape: "square", mark: nil, size: 15 * $0.scale)?.size.height ?? 0 }
        #expect(heights == heights.sorted())
        #expect(Set(heights).count == 3)
    }

    @Test func markersAreOneCharacterWithTheLookOfTheText() throws {
        let font = NSFont.systemFont(ofSize: 20)
        let bullet = ListMarker.bullet("•").string(attributes: [.font: font])
        #expect(bullet.string == "•")
        #expect(bullet.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == font)
        let box = ListMarker.checkbox(shape: "square", mark: nil, scale: 1).string(attributes: [.font: font])
        #expect(box.length == 1)
        let attachment = try #require(box.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment)
        #expect(attachment.image != nil)
        #expect(abs(attachment.bounds.midY - font.capHeight / 2) < 0.001)
        // A shape the system doesn't know leaves its place empty.
        let unknown = ListMarker.checkbox(shape: "no.such.symbol", mark: "checkmark", scale: 1).string(attributes: [:])
        #expect((unknown.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment)?.image == nil)
    }
}
