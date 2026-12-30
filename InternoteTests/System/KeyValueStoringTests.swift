import Foundation
import Testing

@testable import Internote

@MainActor
struct KeyValueStoringTests {
    let temporary: TemporaryUserDefaults

    init() throws {
        self.temporary = try TemporaryUserDefaults()
    }

    @Test func userDefaultsStoresReadsAndRemovesValues() {
        let store: any KeyValueStoring = self.temporary.defaults
        store.set("german", forKey: "language")
        #expect(store.object(forKey: "language") as? String == "german")
        store.removeObject(forKey: "language")
        #expect(store.object(forKey: "language") == nil)
    }
}
