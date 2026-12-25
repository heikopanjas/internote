import AppKit

/// The sidebar's outline: the Delete keys send `delete(_:)` up the responder chain, like Edit › Delete.
@MainActor
internal final class SidebarOutlineView: NSOutlineView {
    /// Backspace and forward delete, as AppKit reports them.
    private static let deleteKeys: Set<String> = ["\u{7F}", "\u{F728}"]

    override internal func keyDown(with event: NSEvent) {
        if let characters = event.charactersIgnoringModifiers, Self.deleteKeys.contains(characters) == true {
            _ = self.tryToPerform(#selector(NSText.delete(_:)), with: self)
            return
        }
        super.keyDown(with: event)
    }
}

/// An open item's checkbox in the sidebar.
@MainActor
internal final class SidebarTodoButton: NSButton {
    internal private(set) var todo: OpenTodo?

    internal convenience init(todo: OpenTodo, target: AnyObject, action: Selector) {
        self.init(checkboxWithTitle: "", target: target, action: action)
        self.todo = todo
        self.allowsMixedState = true
        self.state = todo.todo.state == .partial ? .mixed : .off
        // The item's text is a label beside the checkbox, which has no title itself.
        self.setAccessibilityLabel(todo.todo.text)
    }
}

/// An open item's row: its checkbox, then its text as a label like every other sidebar row, so it gets the same font and
/// the sidebar's text color.
@MainActor
internal final class SidebarTodoView: NSTableCellView {
    internal let checkbox: SidebarTodoButton

    /// The outline view sets this to its row size in effect. A size the checkbox got earlier doesn't last on macOS 26.
    override internal var rowSizeStyle: NSTableView.RowSizeStyle {
        didSet {
            self.checkbox.controlSize = self.rowSizeStyle == .small ? .small : .regular
        }
    }

    internal init(todo: OpenTodo, target: AnyObject, action: Selector) {
        self.checkbox = SidebarTodoButton(todo: todo, target: target, action: action)
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: todo.todo.text)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.textField = label
        let stack = NSStackView(views: [self.checkbox, label])
        stack.orientation = .horizontal
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}
