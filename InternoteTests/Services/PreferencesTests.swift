import Foundation
import Testing

@testable import Internote

@MainActor
struct PreferencesTests {
    @Test func defaultsApplyToAnEmptyStore() {
        let preferences = Preferences(store: KeyValueStoreDouble())
        #expect(preferences.notesFolderBookmark == nil)
        #expect(preferences.defaultCaptureContext == "")
        #expect(preferences.lastCaptureContext == "")
        #expect(preferences.typographySettings == .standard)
    }

    @Test func unknownTypographyValuesResetOnlyTheirChoice() {
        let store = KeyValueStoreDouble(values: [
            Preferences.Key.readingFont.rawValue: "comic-sans", Preferences.Key.textSize.rawValue: TextSize.large.rawValue,
            Preferences.Key.hyphenation.rawValue: "no", Preferences.Key.ligatures.rawValue: false
        ])
        let settings = Preferences(store: store).typographySettings
        #expect(settings.readingFont == .newYork)
        #expect(settings.textSize == .large)
        #expect(settings.hyphenation == true)
        #expect(settings.ligatures == false)
    }

    @Test func valuesRoundTrip() {
        let store = KeyValueStoreDouble()
        let preferences = Preferences(store: store)
        preferences.notesFolderBookmark = Data([1, 2, 3])
        preferences.defaultCaptureContext = "Haushalt"
        preferences.lastCaptureContext = "Arbeit"
        preferences.typographySettings = TypographySettingsViewControllerTests.changed
        #expect(preferences.openNotes.isEmpty == true)
        #expect(preferences.activeNote == 0)
        #expect(preferences.mainWindowFrame == nil)
        #expect(preferences.sourceSettings == SourceSettings.standard())
        let source = SourceSettings(fontFamily: "Menlo", textSize: .large, lineSpacing: .loose, paragraphSpacing: .compact, characterSpacing: .tight)
        preferences.sourceSettings = source
        #expect(preferences.sourceSettings == source)
        preferences.openNotes = ["a.org", "sub/b.org"]
        preferences.activeNote = 1
        preferences.mainWindowFrame = "100 100 800 600 0 0 1440 900 "
        #expect(preferences.openNotes == ["a.org", "sub/b.org"])
        #expect(preferences.activeNote == 1)
        #expect(preferences.mainWindowFrame == "100 100 800 600 0 0 1440 900 ")
        #expect(preferences.typographySettings == TypographySettingsViewControllerTests.changed)
        #expect(preferences.lastCaptureContext == "Arbeit")
        #expect(preferences.notesFolderBookmark == Data([1, 2, 3]))
        #expect(preferences.defaultCaptureContext == "Haushalt")
        #expect(Set(store.writtenKeys) == Set(Preferences.Key.allCases.map(\.rawValue)))
    }

    @Test func contextIsStoredWithoutSurroundingWhitespace() {
        let preferences = Preferences(store: KeyValueStoreDouble())
        preferences.defaultCaptureContext = "  Arbeit \n"
        #expect(preferences.defaultCaptureContext == "Arbeit")
    }

    @Test func valuesOfTheWrongTypeFallBackToDefaults() {
        let store = KeyValueStoreDouble(values: [
            Preferences.Key.notesFolderBookmark.rawValue: "not data",
            Preferences.Key.defaultCaptureContext.rawValue: 7,
            Preferences.Key.lastCaptureContext.rawValue: false
        ])
        let preferences = Preferences(store: store)
        #expect(preferences.notesFolderBookmark == nil)
        #expect(preferences.defaultCaptureContext == "")
        #expect(preferences.lastCaptureContext == "")
    }

    @Test func clearingTheBookmarkRemovesIt() {
        let preferences = Preferences(store: KeyValueStoreDouble())
        preferences.notesFolderBookmark = Data([1])
        preferences.notesFolderBookmark = nil
        #expect(preferences.notesFolderBookmark == nil)
    }

    @Test func valuesPersistAcrossInstances() {
        let temporary = TemporaryUserDefaults()
        let first = Preferences(store: temporary.defaults)
        first.notesFolderBookmark = Data([4, 5])
        first.defaultCaptureContext = "Projekte"

        let second = Preferences(store: temporary.defaults)
        #expect(second.notesFolderBookmark == Data([4, 5]))
        #expect(second.defaultCaptureContext == "Projekte")
    }
}
