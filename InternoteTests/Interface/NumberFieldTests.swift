import AppKit
import Testing

@testable import Internote

@MainActor
struct NumberFieldTests {
    /// A percentage from 0 to 50.
    func make() -> NumberField {
        return NumberField(label: "Space", range: 0.0 ... 0.5, step: 5, unit: "%", factor: 100)
    }

    func type(_ text: String, into field: NumberField) {
        field.field.stringValue = text
        field.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    }

    @Test func showsTheValueInItsUnit() {
        let field = self.make()
        field.show(0.2)
        #expect(field.field.doubleValue == 20)
        #expect(field.stepper.doubleValue == 20)
        #expect(field.subviews(of: NSTextField.self).last?.stringValue == "%")
        #expect(field.field.accessibilityLabel() == "Space")
        #expect(NumberField(coder: NSCoder()) == nil)
    }

    @Test(arguments: [("25", 0.25), ("2.5", 0.025), ("2,5", 0.025), ("50", 0.5)])
    func numbersAreReportedAsTheyAreTyped(text: String, expected: Double) {
        let field = self.make()
        var reported: [Double] = []
        field.onChange = { reported.append($0) }
        self.type(text, into: field)
        #expect(reported == [expected])
    }

    @Test(arguments: ["", "x", "51", "-1"])
    func anythingElseIsReplacedByTheLastNumber(text: String) {
        let field = self.make()
        field.show(0.2)
        var changes = 0
        field.onChange = { _ in changes += 1 }
        self.type(text, into: field)
        #expect(changes == 0)
        #expect(field.field.stringValue == text)
        field.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
        #expect(field.field.doubleValue == 20)
    }

    @Test func theArrowsChangeTheNumber() {
        let field = self.make()
        var reported: [Double] = []
        field.onChange = { reported.append($0) }
        field.stepper.doubleValue = 30
        field.stepped(field.stepper)
        #expect(reported == [0.3])
        #expect(field.field.doubleValue == 30)
    }

    @Test func whatIsBeingTypedStays() {
        let field = self.make()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = field
        field.show(0.2)
        window.makeFirstResponder(field.field)
        field.field.currentEditor()?.string = "2."
        field.show(0.02)
        #expect(field.field.currentEditor()?.string == "2.")
        #expect(field.stepper.doubleValue == 2)
    }
}
