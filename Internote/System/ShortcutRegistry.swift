import KeyboardShortcuts

/// Registers handlers for the app's global keyboard shortcuts, replaceable in tests.
@MainActor
internal struct ShortcutRegistry {
    internal static let live = ShortcutRegistry(onKeyDown: KeyboardShortcuts.onKeyDown)

    internal let onKeyDown: @MainActor (KeyboardShortcuts.Name, @escaping () -> Void) -> Void
}
