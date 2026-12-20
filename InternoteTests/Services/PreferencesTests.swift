import Foundation
import Testing

@testable import Internote

@MainActor
struct PreferencesTests {
    @Test func defaultsApplyToAnEmptyStore() {
        let preferences = Preferences(store: KeyValueStoreDouble())
        #expect(preferences.notesFolderBookmark == nil)
        #expect(preferences.defaultCaptureContext == "")
    }

    @Test func valuesRoundTrip() {
        let store = KeyValueStoreDouble()
        let preferences = Preferences(store: store)
        preferences.notesFolderBookmark = Data([1, 2, 3])
        preferences.defaultCaptureContext = "Haushalt"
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
            Preferences.Key.defaultCaptureContext.rawValue: 7
        ])
        let preferences = Preferences(store: store)
        #expect(preferences.notesFolderBookmark == nil)
        #expect(preferences.defaultCaptureContext == "")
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
