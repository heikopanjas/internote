import Foundation

/// The user's settings, stored in a key-value store. Values that are missing or of the wrong type read as the defaults.
/// KeyboardShortcuts stores the capture shortcut itself.
@MainActor
internal final class Preferences {
    internal enum Key: String, CaseIterable {
        case notesFolderBookmark
        case readingFont
        case textSize
        case figures
        case lineSpacing
        case paragraphSpacing
        case characterSpacing
        case textAlignment
        case lineLength
        case hyphenation
        case ligatures
        case bulletStyle
        case checkboxStyle
        case checkboxSize
        case customFont
        case customTextSize
        case customLineSpacing
        case customParagraphSpacing
        case customCharacterSpacing
        case customLineLength
        case openNotes
        case activeNote
        case mainWindowFrame
        case helpWindowFrame
        case sourceFontFamily
        case sourceTextSize
        case sourceLineSpacing
        case sourceParagraphSpacing
        case sourceCharacterSpacing
        case captureHints
        case aiModel
        case aiEffort
        case aiAllowedWebsites
        case standardSharing
        case propertiesTextSize
        case propertyPlaces
        case sidebarLocks
        case textContrast
        case paperWholeWindow
        case paperPage
        case paperTitleBar
        case paperSidebar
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
            settings.lineLength = self.value(for: .lineLength, fallback: standard.lineLength)
            settings.hyphenation = (self.store.object(forKey: Key.hyphenation.rawValue) as? Bool) ?? standard.hyphenation
            settings.ligatures = (self.store.object(forKey: Key.ligatures.rawValue) as? Bool) ?? standard.ligatures
            settings.bullets = self.value(for: .bulletStyle, fallback: standard.bullets)
            settings.checkboxes = self.value(for: .checkboxStyle, fallback: standard.checkboxes)
            settings.checkboxSize = self.value(for: .checkboxSize, fallback: standard.checkboxSize)
            settings.contrast = self.value(for: .textContrast, fallback: standard.contrast)
            settings.customFont = (self.store.object(forKey: Key.customFont.rawValue) as? String).flatMap(CustomFont.init(name:))
            settings.customTextSize = self.number(for: .customTextSize, in: TypographySettings.textSizes)
            settings.customLineSpacing = (self.store.object(forKey: Key.customLineSpacing.rawValue) as? [Double]).flatMap(CustomLineSpacing.init(numbers:))
            settings.customParagraphSpacing = (self.store.object(forKey: Key.customParagraphSpacing.rawValue) as? [Double]).flatMap(CustomParagraphSpacing.init(numbers:))
            settings.customCharacterSpacing = self.number(for: .customCharacterSpacing, in: TypographySettings.characterSpacings)
            settings.customLineLength = (self.store.object(forKey: Key.customLineLength.rawValue) as? Int).flatMap { TypographySettings.lineLengths.contains($0) ? $0 : nil }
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
            self.store.set(newValue.lineLength.rawValue, forKey: Key.lineLength.rawValue)
            self.store.set(newValue.hyphenation, forKey: Key.hyphenation.rawValue)
            self.store.set(newValue.ligatures, forKey: Key.ligatures.rawValue)
            self.store.set(newValue.bullets.rawValue, forKey: Key.bulletStyle.rawValue)
            self.store.set(newValue.checkboxes.rawValue, forKey: Key.checkboxStyle.rawValue)
            self.store.set(newValue.checkboxSize.rawValue, forKey: Key.checkboxSize.rawValue)
            self.store.set(newValue.contrast.rawValue, forKey: Key.textContrast.rawValue)
            self.store.set(newValue.customFont?.name, forKey: Key.customFont.rawValue)
            self.store.set(newValue.customTextSize, forKey: Key.customTextSize.rawValue)
            self.store.set(newValue.customLineSpacing?.numbers, forKey: Key.customLineSpacing.rawValue)
            self.store.set(newValue.customParagraphSpacing?.numbers, forKey: Key.customParagraphSpacing.rawValue)
            self.store.set(newValue.customCharacterSpacing, forKey: Key.customCharacterSpacing.rawValue)
            self.store.set(newValue.customLineLength, forKey: Key.customLineLength.rawValue)
        }
    }

    /// A stored number, or nil for none and for one outside the range.
    private func number(for key: Key, in range: ClosedRange<Double>) -> Double? {
        return (self.store.object(forKey: key.rawValue) as? Double).flatMap { range.contains($0) == true ? $0 : nil }
    }

    private func value<Value: RawRepresentable>(for key: Key, fallback: Value) -> Value where Value.RawValue == String {
        return (self.store.object(forKey: key.rawValue) as? String).flatMap { Value(rawValue: $0) } ?? fallback
    }

    /// The look of a note's source. A family that isn't stored reads as the standard one: Triplicate A Code where installed. The contrast is
    /// the notes', and only stored with the Typography settings.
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
            settings.contrast = self.value(for: .textContrast, fallback: settings.contrast)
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

    /// The paper tones of the window; white unless chosen otherwise.
    internal var paperSettings: PaperSettings {
        get {
            return PaperSettings(
                isWholeWindow: (self.store.object(forKey: Key.paperWholeWindow.rawValue) as? Bool) ?? true, page: self.value(for: .paperPage, fallback: .white),
                titleBar: self.value(for: .paperTitleBar, fallback: .white), sidebar: self.value(for: .paperSidebar, fallback: .white))
        }
        set {
            self.store.set(newValue.isWholeWindow, forKey: Key.paperWholeWindow.rawValue)
            self.store.set(newValue.page.rawValue, forKey: Key.paperPage.rawValue)
            self.store.set(newValue.titleBar.rawValue, forKey: Key.paperTitleBar.rawValue)
            self.store.set(newValue.sidebar.rawValue, forKey: Key.paperSidebar.rawValue)
        }
    }

    /// Where the New Note panel shows its keyboard shortcuts; at the bottom unless chosen otherwise.
    internal var captureHints: CaptureHints {
        get {
            return self.value(for: .captureHints, fallback: .bottom)
        }
        set {
            self.store.set(newValue.rawValue, forKey: Key.captureHints.rawValue)
        }
    }

    /// The model that answers AI queries.
    internal var modelChoice: ModelChoice {
        get {
            let effort = (self.store.object(forKey: Key.aiEffort.rawValue) as? String).flatMap(ReasoningEffort.init(rawValue:))
            return (self.store.object(forKey: Key.aiModel.rawValue) as? String).flatMap { ModelChoice(stored: $0, effort: effort) } ?? .standard
        }
        set {
            self.store.set(newValue.stored, forKey: Key.aiModel.rawValue)
            self.store.set(newValue.effort?.rawValue, forKey: Key.aiEffort.rawValue)
        }
    }

    /// The websites AI queries may read without asking, each once, by name.
    internal var allowedDomains: [WebDomain] {
        get {
            return ((self.store.object(forKey: Key.aiAllowedWebsites.rawValue) as? [String]) ?? []).compactMap(WebDomain.init)
        }
        set {
            self.store.set(Set(newValue).sorted().map(\.name), forKey: Key.aiAllowedWebsites.rawValue)
        }
    }

    /// The sharing of notes without one of their own; the user is asked about them unless chosen otherwise.
    internal var standardSharing: NoteSharing {
        get {
            return self.value(for: .standardSharing, fallback: .protected)
        }
        set {
            self.store.set(newValue.rawValue, forKey: Key.standardSharing.rawValue)
        }
    }

    /// The size of the text in the popup for properties; the sidebar's unless chosen otherwise.
    internal var propertiesTextSize: PropertiesTextSize {
        get {
            return self.value(for: .propertiesTextSize, fallback: .sidebar)
        }
        set {
            self.store.set(newValue.rawValue, forKey: Key.propertiesTextSize.rawValue)
        }
    }

    /// Where each property of a note shows; the standard place for one that isn't stored.
    internal var propertyPlaces: [NoteProperty: PropertyPlace] {
        get {
            let stored = (self.store.object(forKey: Key.propertyPlaces.rawValue) as? [String: String]) ?? [:]
            return NoteProperty.allCases.reduce(into: [:]) { places, property in
                places[property] = stored[property.rawValue].flatMap(PropertyPlace.init(rawValue:))
            }
        }
        set {
            self.store.set(Dictionary(uniqueKeysWithValues: newValue.map { ($0.rawValue, $1.rawValue) }), forKey: Key.propertyPlaces.rawValue)
        }
    }

    /// Whether the sidebar has a lock beside the notes with a sharing of their own.
    internal var showsSidebarLocks: Bool {
        get {
            return (self.store.object(forKey: Key.sidebarLocks.rawValue) as? Bool) ?? false
        }
        set {
            self.store.set(newValue, forKey: Key.sidebarLocks.rawValue)
        }
    }

    /// How the interface shows the properties of notes.
    internal var propertiesDisplay: PropertiesDisplay {
        return PropertiesDisplay(standardSharing: self.standardSharing, places: self.propertyPlaces)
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

    /// The path of the active tab's note. Up to 0.12 this was its index in `openNotes`.
    internal var activeNote: String? {
        get {
            let stored = self.store.object(forKey: Key.activeNote.rawValue)
            if let index = stored as? Int, self.openNotes.indices.contains(index) == true {
                return self.openNotes[index]
            }
            return stored as? String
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

    /// The Help window's frame, in the same form.
    internal var helpWindowFrame: String? {
        get {
            return self.store.object(forKey: Key.helpWindowFrame.rawValue) as? String
        }
        set {
            self.store.set(newValue, forKey: Key.helpWindowFrame.rawValue)
        }
    }
}
