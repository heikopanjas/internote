import AppKit
import Testing

@testable import Internote

@MainActor
struct PaperToneTests {
    static func hex(_ color: NSColor?) throws -> Int {
        let color = try #require(color?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent].reduce(0) { $0 << 8 | Int(($1 * 255).rounded()) }
    }

    /// The WCAG contrast of a text color, which may be transparent, on a ground.
    static func contrast(_ text: NSColor, on ground: NSColor) throws -> CGFloat {
        let ground = try #require(ground.usingColorSpace(.sRGB))
        let text = try #require(text.usingColorSpace(.sRGB))
        let mixed = try #require(ground.blended(withFraction: text.alphaComponent, of: text.withAlphaComponent(1)))
        let luminance = { (color: NSColor) -> CGFloat in
            let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        return (luminance(ground) + 0.05) / (luminance(mixed) + 0.05)
    }

    /// The colors measured from Rex.
    @Test func whiteIsTheLookBefore() throws {
        let white = PaperTone.white
        #expect(white.page == .textBackgroundColor)
        #expect(try Self.hex(white.titleBar) == 0xF8F8F8)
        #expect(try Self.hex(white.hairline) == 0xE7E7E7)
        #expect(try Self.hex(white.tabTrack) == 0xEEEEEE)
        #expect(try Self.hex(white.tabEdge) == 0xE2E2E2)
        #expect(white.sidebar == nil)
        #expect(try Self.hex(NoteTabBarView.dimmedTextColor) == 0)
        #expect(NoteTabBarView.dimmedTextColor.alphaComponent == 0.635)
    }

    @Test(arguments: PaperTone.allCases)
    func textIsEasyToReadOnEveryTone(tone: PaperTone) throws {
        for contrast in TextContrast.allCases {
            #expect(try Self.contrast(contrast.textColor, on: tone.page) >= 7)
        }
        #expect(try Self.contrast(TextContrast.soft.textColor, on: tone.page) < Self.contrast(TextContrast.normal.textColor, on: tone.page))
        #expect(try Self.contrast(TextContrast.normal.textColor, on: tone.page) < Self.contrast(TextContrast.strong.textColor, on: tone.page))
        #expect(try Self.contrast(NoteTabBarView.dimmedTextColor, on: tone.tabTrack) >= 4.5)
    }

    @Test func everyToneLooksDifferent() throws {
        for color in [\PaperTone.page, \.titleBar, \.hairline, \.tabTrack, \.tabEdge] {
            #expect(try Set(PaperTone.allCases.map { try Self.hex($0[keyPath: color]) }).count == PaperTone.allCases.count)
        }
        #expect(try Set(PaperTone.allCases.compactMap(\.sidebar).map { try Self.hex($0) }).count == PaperTone.allCases.count - 1)
        #expect(PaperTone.allCases.map(\.displayName) == ["White", "Eggshell", "Ivory", "Sepia", "Blue", "Gray"])
        #expect(try Self.hex(PaperTone.blue.page) == 0xE7EEFD)
        #expect(try Self.hex(PaperTone.eggshell.page) == 0xF8F6F0)
    }

    @Test func theWholeWindowHasThePagesTone() {
        let whole = PaperSettings(page: .sepia, titleBar: .gray, sidebar: .ivory)
        #expect([whole.titleBar, whole.sidebar] == [.sepia, .sepia])
        let single = PaperSettings(isWholeWindow: false, page: .sepia, titleBar: .gray, sidebar: .ivory)
        #expect([single.page, single.titleBar, single.sidebar] == [.sepia, .gray, .ivory])
    }

    @Test func theAppIsAlwaysLight() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSRequiresAquaSystemAppearance") as? Bool == true)
    }
}
