import Foundation

/// The lines of a byte stream, without their line breaks. Only a line feed ends a line, with or without a carriage return before it.
/// Foundation's `lines` also splits at Unicode line separators, which may appear inside a JSON string, and would cut an event in two.
internal struct LineSequence<Bytes: AsyncSequence & Sendable>: AsyncSequence, Sendable where Bytes.Element == UInt8 {
    internal struct Iterator: AsyncIteratorProtocol {
        internal var bytes: Bytes.AsyncIterator

        internal mutating func next() async throws -> Data? {
            var line = Data()
            while let byte = try await self.bytes.next() {
                if byte == UInt8(ascii: "\n") {
                    return (line.last == UInt8(ascii: "\r")) ? line.dropLast() : line
                }
                line.append(byte)
            }
            // The last line may lack its line break.
            return (line.isEmpty == true) ? nil : line
        }
    }

    internal let bytes: Bytes

    internal func makeAsyncIterator() -> Iterator {
        return Iterator(bytes: self.bytes.makeAsyncIterator())
    }
}
