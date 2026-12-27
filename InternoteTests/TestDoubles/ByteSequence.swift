import Foundation

/// Bytes that arrive one by one, and an error after the last one when the connection is meant to break.
struct ByteSequence: AsyncSequence, Sendable {
    struct Iterator: AsyncIteratorProtocol {
        var bytes: Data.Iterator
        let error: (any Error)?

        mutating func next() async throws -> UInt8? {
            if let byte = self.bytes.next() {
                return byte
            }
            if let error = self.error {
                throw error
            }
            return nil
        }
    }

    let data: Data
    var error: (any Error & Sendable)?

    func makeAsyncIterator() -> Iterator {
        return Iterator(bytes: self.data.makeIterator(), error: self.error)
    }
}
