import Foundation

/// The user's settings, stored in a key-value store. Values that are missing or of the wrong type read as the defaults.
/// KeyboardShortcuts stores the capture shortcut itself.
@MainActor
internal final class Preferences {
    internal enum Key: String, CaseIterable {
        case notesFolderBookmark
        case defaultCaptureContext
        case lastCaptureContext
        case readingFont
        case textSize
        case figures
        case lineSpacing
        case paragraphSpacing
        case characterSpacing
        case textAlignment
        case hyphenation
        case ligatures
        case openNotes
        case activeNote
        case mainWindowFrame
        case sourceFontFamily
        case sourceTextSize
        case sourceLineSpacing
        case sourceParagraphSpacing
        case sourceCharacterSpacing
    }

    private let store: any KeyValueStoring

    internal init(store: any KeyValueStoring) {
        self.store = store
    }

    /// Bookmark data of the notes folder, so a renamed or moved folder is still found. Nil until the user chooses a folder.
    internal var notesFolderBookmark: Data? {
        get {
            return self.store.object(forKey: Key.notesFolderBookmark.rawValue) as? Data
        }
        set {
            self.store.set(newValue, forKey: Key.notesFolderBookmark.rawValue)
        }
    }

    /// The Typography settings. Each choice is stored on its own, so an unknown value resets only that choice.
    internal var typographySettings: TypographySettings {
        get {
            let standard = TypographySettings.standard
            var settings = TypographySettings()
            settings.readingFont = self.value(for: .readingFont, fallback: standard.readingFont)
            settings.textSize = self.value(for: .textSize, fallback: standard.textSize)
            settings.figures = self.value(for: .figures, fallback: standard.figures)
            settings.lineSpacing = self.value(for: .lineSpacing, fallback: standard.lineSpacing)
            settings.paragraphSpacing = self.value(for: .paragraphSpacing, fallback: standard.paragraphSpacing)
            settings.characterSpacing = self.value(for: .characterSpacing, fallback: standard.characterSpacing)
            settings.alignment = self.value(for: .textAlignment, fallback: standard.alignment)
            settings.hyphenation = (self.store.object(forKey: Key.hyphenation.rawValue) as? Bool) ?? standard.hyphenation
            settings.ligatures = (self.store.object(forKey: Key.ligatures.rawValue) as? Bool) ?? standard.ligatures
            return settings
        }
        set {
            self.store.set(newValue.readingFont.rawValue, forKey: Key.readingFont.rawValue)
            self.store.set(newValue.textSize.rawValue, forKey: Key.textSize.rawValue)
            self.store.set(newValue.figures.rawValue, forKey: Key.figures.rawValue)
            self.store.set(newValue.lineSpacing.rawValue, forKey: Key.lineSpacing.rawValue)
            self.store.set(newValue.paragraphSpacing.rawValue, forKey: Key.paragraphSpacing.rawValue)
            self.store.set(newValue.characterSpacing.rawValue, forKey: Key.characterSpacing.rawValue)
            self.store.set(newValue.alignment.rawValue, forKey: Key.textAlignment.rawValue)
            self.store.set(newValue.hyphenation, forKey: Key.hyphenation.rawValue)
            self.store.set(newValue.ligatures, forKey: Key.ligatures.rawValue)
        }
    }

    private func value<Value: RawRepresentable>(for key: Key, fallback: Value) -> Value where Value.RawValue == String {
        return (self.store.object(forKey: key.rawValue) as? String).flatMap { Value(rawValue: $0) } ?? fallback
    }

    /// The look of a note's source. A family that isn't stored reads as the standard one: Triplicate A Code where installed.
    internal var sourceSettings: SourceSettings {
        get {
            var settings = SourceSettings.standard()
            if let family = self.store.object(forKey: Key.sourceFontFamily.rawValue) as? String {
                settings.fontFamily = family
            }
            settings.textSize = self.value(for: .sourceTextSize, fallback: settings.textSize)
            settings.lineSpacing = self.value(for: .sourceLineSpacing, fallback: settings.lineSpacing)
            settings.paragraphSpacing = self.value(for: .sourceParagraphSpacing, fallback: settings.paragraphSpacing)
            settings.characterSpacing = self.value(for: .sourceCharacterSpacing, fallback: settings.characterSpacing)
            return settings
        }
        set {
            self.store.set(newValue.fontFamily, forKey: Key.sourceFontFamily.rawValue)
            self.store.set(newValue.textSize.rawValue, forKey: Key.sourceTextSize.rawValue)
            self.store.set(newValue.lineSpacing.rawValue, forKey: Key.sourceLineSpacing.rawValue)
            self.store.set(newValue.paragraphSpacing.rawValue, forKey: Key.sourceParagraphSpacing.rawValue)
            self.store.set(newValue.characterSpacing.rawValue, forKey: Key.sourceCharacterSpacing.rawValue)
        }
    }

    /// The notes open in tabs, by path in the notes folder, left to right; reopened at launch.
    internal var openNotes: [String] {
        get {
            return (self.store.object(forKey: Key.openNotes.rawValue) as? [String]) ?? []
        }
        set {
            self.store.set(newValue, forKey: Key.openNotes.rawValue)
        }
    }

    /// The index of the active tab in `openNotes`.
    internal var activeNote: Int {
        get {
            return (self.store.object(forKey: Key.activeNote.rawValue) as? Int) ?? 0
        }
        set {
            self.store.set(newValue, forKey: Key.activeNote.rawValue)
        }
    }

    /// The main window's frame, as `NSWindow.frameDescriptor` writes it; nil until the window moved or resized.
    internal var mainWindowFrame: String? {
        get {
            return self.store.object(forKey: Key.mainWindowFrame.rawValue) as? String
        }
        set {
            self.store.set(newValue, forKey: Key.mainWindowFrame.rawValue)
        }
    }

    /// The context of the last saved capture, which new captures start in when no default context is set.
    internal var lastCaptureContext: String {
        get {
            return (self.store.object(forKey: Key.lastCaptureContext.rawValue) as? String) ?? ""
        }
        set {
            self.store.set(newValue, forKey: Key.lastCaptureContext.rawValue)
        }
    }

    /// The context that new captures start in. Empty means Inbox.
    internal var defaultCaptureContext: String {
        get {
            return (self.store.object(forKey: Key.defaultCaptureContext.rawValue) as? String) ?? ""
        }
        set {
            self.store.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Key.defaultCaptureContext.rawValue)
        }
    }
}
