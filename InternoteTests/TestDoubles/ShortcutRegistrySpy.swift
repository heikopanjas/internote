import KeyboardShortcuts

@testable import Internote

/// Keeps registered shortcut handlers so tests can press the shortcut.
@MainActor
final class ShortcutRegistrySpy {
    private(set) var handlers: [KeyboardShortcuts.Name: () -> Void] = [:]

    var registry: ShortcutRegistry {
        return ShortcutRegistry { name, handler in
            self.handlers[name] = handler
        }
    }

    func press(_ name: KeyboardShortcuts.Name) {
        self.handlers[name]?()
    }
}
