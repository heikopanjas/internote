import Foundation

@testable import Internote

extension RecoveryStore {
    /// Leaves a record behind, as an earlier session did. Records are written in the background, in order only within one store, so
    /// a library that starts next would not wait for this one.
    static func leave(_ record: RecoveryRecord, in directory: URL) async {
        let store = RecoveryStore(directory: directory)
        store.write(record)
        await store.finish()
    }
}
