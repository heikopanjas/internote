import AppKit
import Testing

@testable import Internote

@MainActor
struct TitleBarButtonTests {
    /// The asset catalog has the symbol twice, since the system doesn't have it before macOS 27.
    @Test func thePropertiesSymbolIsInTheAssetCatalog() throws {
        let button = TitleBarButton.properties()
        let outlined = try #require(button.image)
        #expect(outlined.isTemplate == true)
        button.isFilled = true
        let filled = try #require(button.image)
        #expect(filled.tiffRepresentation != outlined.tiffRepresentation)
        button.isFilled = false
        #expect(button.image?.tiffRepresentation == outlined.tiffRepresentation)
        #expect(button.toolTip == "Properties")
        #expect(button.accessibilityLabel() == "Properties")
        #expect(button.refusesFirstResponder == true)
        #expect(TitleBarButton(coder: NSCoder()) == nil)
    }
}
