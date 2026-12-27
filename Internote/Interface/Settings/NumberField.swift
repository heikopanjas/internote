import AppKit

/// A number with its unit and arrows to change it, for a setting's own value. Every number in the range is reported as it is typed; what
/// is no such number is replaced by the last one when the field loses the focus.
@MainActor
internal final class NumberField: NSStackView, NSTextFieldDelegate {
    private static let fieldWidth: CGFloat = 46

    internal let field = NSTextField(string: "")
    internal let stepper = NSStepper()
    /// Called with every number the user enters.
    internal var onChange: (Double) -> Void = { _ in }

    private let range: ClosedRange<Double>
    /// What one of the setting is in the shown unit, such as 100 for a percentage.
    private let factor: Double

    /// `range` is the setting's; `step` is in the shown unit.
    internal init(label: String, range: ClosedRange<Double>, step: Double, unit: String, factor: Double = 1) {
        self.range = range
        self.factor = factor
        super.init(frame: .zero)
        self.field.alignment = .right
        self.field.delegate = self
        self.field.setAccessibilityLabel(label)
        self.field.widthAnchor.constraint(equalToConstant: Self.fieldWidth).isActive = true
        self.stepper.minValue = range.lowerBound * factor
        self.stepper.maxValue = range.upperBound * factor
        self.stepper.increment = step
        self.stepper.valueWraps = false
        self.stepper.target = self
        self.stepper.action = #selector(self.stepped(_:))
        self.stepper.setAccessibilityLabel(label)
        self.spacing = 4
        self.alignment = .centerY
        self.setViews([self.field, self.stepper, NSTextField(labelWithString: unit)], in: .leading)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Shows the setting's value. What is being typed stays as it is.
    internal func show(_ value: Double) -> Void {
        self.stepper.doubleValue = value * self.factor
        if self.field.currentEditor() == nil {
            self.showStepperValue()
        }
    }

    private func showStepperValue() -> Void {
        self.field.stringValue = self.stepper.doubleValue.formatted(.number.precision(.fractionLength(0 ... 2)).grouping(.never))
    }

    @objc internal func stepped(_ sender: Any?) -> Void {
        self.showStepperValue()
        self.onChange(self.stepper.doubleValue / self.factor)
    }

    internal func controlTextDidChange(_ notification: Notification) {
        // Both decimal signs work, whatever the system's region.
        if let number = Double(self.field.stringValue.replacing(",", with: ".")), self.range.contains(number / self.factor) == true {
            self.stepper.doubleValue = number
            self.onChange(number / self.factor)
        }
    }

    internal func controlTextDidEndEditing(_ notification: Notification) {
        self.showStepperValue()
    }
}
