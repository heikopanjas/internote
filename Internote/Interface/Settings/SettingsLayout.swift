import AppKit

/// Shared layout for Settings panes: a fixed landscape width, a label column, and small notes.
@MainActor
internal enum SettingsLayout {
    internal static let margin: CGFloat = 24
    /// Every pane has this width, so the window keeps a landscape shape across tabs.
    internal static let paneWidth: CGFloat = 640
    internal static let controlColumnWidth: CGFloat = 400
    /// Extra space above the first row of a group.
    internal static let groupSpacing: CGFloat = 14

    /// Wraps the content in a view of the pane width with the standard margins.
    internal static func container(for content: NSView) -> NSView {
        let container = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: Self.paneWidth),
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: Self.margin),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Self.margin),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.margin),
            content.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -Self.margin)
        ])
        return container
    }

    /// A two-column grid: right-aligned labels and a fixed-width control column.
    internal static func grid(_ rows: [[NSView]]) -> NSGridView {
        let grid = NSGridView(views: rows)
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).width = Self.controlColumnWidth
        grid.rowSpacing = 8
        grid.columnSpacing = 12
        grid.rowAlignment = .firstBaseline
        return grid
    }

    /// Starts a group of rows with extra space above it.
    internal static func startGroup(at index: Int, in grid: NSGridView) -> Void {
        grid.row(at: index).topPadding = Self.groupSpacing
    }

    internal static func label(_ text: String) -> NSTextField {
        return NSTextField(labelWithString: text)
    }

    /// Secondary text in the small system size, wrapping within the control column.
    internal static func note(_ text: String) -> NSTextField {
        let note = NSTextField(wrappingLabelWithString: text)
        note.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = Self.controlColumnWidth
        return note
    }
}
