import Foundation
import Synchronization

@testable import Internote

/// Lets every use of an index fail as long as a test wants it to, and counts them.
final class IndexFailure: Sendable {
    static let busy = SQLiteError(code: 5, message: "locked")
    static let unreadable = SQLiteError(code: 10, message: "disk I/O error")
    static let corrupt = SQLiteError(code: 11, message: "malformed")

    private let state = Mutex<(error: SQLiteError?, uses: Int, remaining: Int)>((nil, 0, .max))

    var uses: Int {
        return self.state.withLock { $0.uses }
    }

    /// `times` limits how often it fails.
    func set(_ error: SQLiteError?, times: Int = .max) {
        self.state.withLock { $0 = (error, $0.uses, times) }
    }

    @Sendable func check() throws {
        let error = self.state.withLock { state -> SQLiteError? in
            state.uses += 1
            guard state.error != nil, state.remaining > 0 else {
                return nil
            }
            state.remaining -= 1
            return state.error
        }
        if let error = error {
            throw error
        }
    }
}
