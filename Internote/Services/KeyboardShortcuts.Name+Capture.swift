import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// The global shortcut that opens the capture panel. ⌃⌥N until the user records another one.
    internal static let capture = Self("capture", initial: .init(.n, modifiers: [.control, .option]))
}
