import Foundation
import Testing

@testable import Internote

@MainActor
struct PreferencesTests {
    @Test func defaultsApplyToAnEmptyStore() {
        let preferences = Preferences(store: KeyValueStoreDouble())
        #expect(preferences.notesFolderBookmark == nil)
        #expect(preferences.typographySettings == .standard)
        #expect(preferences.captureHints == .bottom)
        #expect(preferences.standardSharing == .protected)
        #expect(preferences.propertiesTextSize == .sidebar)
        #expect(preferences.showsSidebarLocks == false)
        #expect(preferences.propertyPlaces.isEmpty == true)
        #expect(preferences.propertiesDisplay == PropertiesDisplay(standardSharing: .protected, places: [.mentions: .header, .size: .popup]))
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
        preferences.typographySettings = TypographySettingsViewControllerTests.changed
        #expect(preferences.openNotes.isEmpty == true)
        #expect(preferences.activeNote == nil)
        #expect(preferences.mainWindowFrame == nil)
        #expect(preferences.helpWindowFrame == nil)
        #expect(preferences.sourceSettings == SourceSettings.standard())
        let source = SourceSettings(fontFamily: "Menlo", textSize: .large, lineSpacing: .loose, paragraphSpacing: .compact, characterSpacing: .tight)
        preferences.sourceSettings = source
        #expect(preferences.sourceSettings == source)
        #expect(preferences.modelChoice == .standard)
        let choice = ModelChoice(provider: .openAI, model: "gpt:x", effort: .extraHigh)
        preferences.modelChoice = choice
        #expect(preferences.modelChoice == choice)
        #expect(preferences.allowedDomains.isEmpty == true)
        preferences.allowedDomains = ["b.org", "a.org", "www.b.org"].compactMap(WebDomain.init)
        #expect(preferences.allowedDomains.map(\.name) == ["a.org", "b.org"])
        store.set(["a.org", "localhost"], forKey: "aiAllowedWebsites")
        #expect(preferences.allowedDomains.map(\.name) == ["a.org"])
        preferences.captureHints = .top
        #expect(preferences.captureHints == .top)
        preferences.standardSharing = .private
        #expect(preferences.standardSharing == .private)
        preferences.propertiesTextSize = .large
        #expect(preferences.propertiesTextSize == .large)
        preferences.showsSidebarLocks = true
        #expect(preferences.showsSidebarLocks == true)
        preferences.propertyPlaces = [.mentions: .both, .size: .header]
        #expect(preferences.propertyPlaces == [.mentions: .both, .size: .header])
        #expect(preferences.propertiesDisplay == PropertiesDisplay(standardSharing: .private, places: [.mentions: .both, .size: .header]))
        // A value that isn't known counts as none.
        store.set(["size": "nowhere", "file": "both", "color": "popup"], forKey: "propertyPlaces")
        #expect(preferences.propertyPlaces == [.file: .both])
        #expect(preferences.paperSettings == PaperSettings())
        let paper = PaperSettings(isWholeWindow: false, page: .ivory, titleBar: .gray, sidebar: .sepia)
        preferences.paperSettings = paper
        #expect(preferences.paperSettings == paper)
        preferences.openNotes = ["a.org", "sub/b.org"]
        preferences.activeNote = "a.org"
        preferences.mainWindowFrame = "100 100 800 600 0 0 1440 900 "
        preferences.helpWindowFrame = "120 120 700 500 0 0 1440 900 "
        #expect(preferences.openNotes == ["a.org", "sub/b.org"])
        #expect(preferences.activeNote == "a.org")
        // Earlier versions stored the index.
        store.set(1, forKey: "activeNote")
        #expect(preferences.activeNote == "sub/b.org")
        store.set(2, forKey: "activeNote")
        #expect(preferences.activeNote == nil)
        #expect(preferences.mainWindowFrame == "100 100 800 600 0 0 1440 900 ")
        #expect(preferences.helpWindowFrame == "120 120 700 500 0 0 1440 900 ")
        #expect(preferences.typographySettings == TypographySettingsViewControllerTests.changed)
        #expect(preferences.notesFolderBookmark == Data([1, 2, 3]))
        #expect(Set(store.writtenKeys) == Set(Preferences.Key.allCases.map(\.rawValue)))
    }

    @Test(arguments: ["", "claude", "claude:", "other:model"])
    func aStoredModelThatCantBeReadIsTheStandardOne(stored: String) {
        let store = KeyValueStoreDouble(values: [Preferences.Key.aiModel.rawValue: stored, Preferences.Key.aiEffort.rawValue: "high"])
        #expect(Preferences(store: store).modelChoice == .standard)
    }

    @Test func customTypographyRoundTripsAndNumbersOutOfRangeAreIgnored() {
        let store = KeyValueStoreDouble()
        var settings = TypographySettings()
        settings.customFont = CustomFont(name: "HelveticaNeue-Light")
        settings.customTextSize = 17.5
        settings.customLineSpacing = CustomLineSpacing(multiple: 1.25, minimum: 1, maximum: 2, between: 0.1)
        settings.customParagraphSpacing = CustomParagraphSpacing(before: 0, after: 0.3)
        settings.customCharacterSpacing = -0.02
        settings.customLineLength = 125
        Preferences(store: store).typographySettings = settings
        #expect(settings.customFont != nil)
        #expect(Preferences(store: store).typographySettings == settings)
        store.set(1_000.0, forKey: Preferences.Key.customTextSize.rawValue)
        store.set(1_000, forKey: Preferences.Key.customLineLength.rawValue)
        #expect(Preferences(store: store).typographySettings.customLineLength == nil)
        store.set("No Such Font", forKey: Preferences.Key.customFont.rawValue)
        #expect(Preferences(store: store).typographySettings.customTextSize == nil)
        #expect(Preferences(store: store).typographySettings.customFont == nil)
        Preferences(store: store).typographySettings = .standard
        #expect(store.values[Preferences.Key.customLineSpacing.rawValue] == nil)
    }

    @Test func valuesOfTheWrongTypeFallBackToDefaults() {
        let store = KeyValueStoreDouble(values: [
            Preferences.Key.notesFolderBookmark.rawValue: "not data"
        ])
        let preferences = Preferences(store: store)
        #expect(preferences.notesFolderBookmark == nil)
    }

    @Test func clearingTheBookmarkRemovesIt() {
        let preferences = Preferences(store: KeyValueStoreDouble())
        preferences.notesFolderBookmark = Data([1])
        preferences.notesFolderBookmark = nil
        #expect(preferences.notesFolderBookmark == nil)
    }

    @Test func valuesPersistAcrossInstances() throws {
        let temporary = try TemporaryUserDefaults()
        let first = Preferences(store: temporary.defaults)
        first.notesFolderBookmark = Data([4, 5])

        let second = Preferences(store: temporary.defaults)
        #expect(second.notesFolderBookmark == Data([4, 5]))
    }
}
