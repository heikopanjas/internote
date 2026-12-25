import Foundation
import KeyboardShortcuts
import Testing

@testable import Internote

@MainActor
struct AppEnvironmentTests {
    @Test func liveEnvironmentMakesLowercaseUUIDsAndReadsTheClock() {
        let live = AppEnvironment.live()
        let id = live.makeID()
        #expect(UUID(uuidString: id) != nil)
        #expect(id == id.lowercased())
        #expect(abs(live.now().timeIntervalSinceNow) < 5)
        #expect(live.library.indexFile.lastPathComponent == "index.sqlite")
    }

    @Test func debugBuildsNeverCheckForUpdates() {
        let live = AppEnvironment.live()
        #expect(AppEnvironment.startsUpdater == false)
        #expect(live.updatesEnabled == false)
        #expect(live.updater.canCheckForUpdates == false)
    }

    /// Every installed copy trusts only this feed and key, so another key needs a plan for changing it.
    @Test func sparkleRequiresASignedFeedAndVerifiedArchives() {
        let info = Bundle.main.infoDictionary ?? [:]
        #expect(info["SUFeedURL"] as? String == "https://heikopanjas.github.io/internote/appcast.xml")
        #expect(info["SUPublicEDKey"] as? String == "3EAx6YeaiX+lC+QQVYR5DNM0UrYSOjdNBDAcR+9Avos=")
        #expect(info["SURequireFeedBundleIdentifier"] as? Bool == true)
        #expect(info["SURequireSignedFeed"] as? Bool == true)
        #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
        // Without this key Sparkle asks at the second launch whether it may check on its own.
        #expect(info["SUEnableAutomaticChecks"] == nil)
    }

    @Test func liveShortcutRegistryAcceptsHandlers() {
        // A name without a shortcut never fires, so registering it has no global effect.
        ShortcutRegistry.live.onKeyDown(KeyboardShortcuts.Name("internoteTestsUnused")) {}
    }
}
