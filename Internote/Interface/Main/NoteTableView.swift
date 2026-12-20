import AppKit

/// The note list's table: the Delete keys send `delete(_:)` up the responder chain, like Edit › Delete.
@MainActor
internal final class NoteTableView: NSTableView {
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
