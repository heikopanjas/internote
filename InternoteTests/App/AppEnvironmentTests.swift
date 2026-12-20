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

    @Test func liveShortcutRegistryAcceptsHandlers() {
        // A name without a shortcut never fires, so registering it has no global effect.
        ShortcutRegistry.live.onKeyDown(KeyboardShortcuts.Name("internoteTestsUnused")) {}
    }
}
