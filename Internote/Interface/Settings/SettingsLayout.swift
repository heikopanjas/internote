import AppKit

/// Shared layout for Settings panes: a fixed landscape width, a label column, and small notes.
@MainActor
internal enum SettingsLayout {
    internal static let margin: CGFloat = 24
    /// Every pane has this width, so the window keeps a landscape shape across tabs.
    internal static let paneWidth: CGFloat = 860
    internal static let controlColumnWidth: CGFloat = 400
    /// The previews of the Typography and Source panes, beside the controls, and the space around their text.
    internal static let previewSize = NSSize(width: 460, height: 500)
    internal static let previewInset = NSSize(width: 20, height: 20)
    /// Extra space above the first row of a group.
    internal static let groupSpacing: CGFloat = 14

    /// Wraps the content in a view of the pane width with the standard margins, at the leading edge or in the middle.
    internal static func container(for content: NSView, isCentered: Bool = false) -> NSView {
        let container = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: Self.paneWidth),
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: Self.margin),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Self.margin),
            isCentered == true
                ? content.centerXAnchor.constraint(equalTo: container.centerXAnchor)
                : content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.margin),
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
        // A taller preview beside the grid must not pull its rows apart.
        grid.setContentHuggingPriority(.required, for: .vertical)
        return grid
    }

    /// Starts a group of rows with extra space above it.
    internal static func startGroup(at index: Int, in grid: NSGridView) -> Void {
        grid.row(at: index).topPadding = Self.groupSpacing
    }

    /// Puts a preview's text on the paper of notes.
    internal static func show(_ tone: PaperTone, behind preview: NSTextView) -> Void {
        preview.backgroundColor = tone.page
        preview.enclosingScrollView?.backgroundColor = tone.page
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
