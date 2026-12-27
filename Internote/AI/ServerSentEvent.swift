import Foundation

/// Reads server-sent events line by line. Both providers send each event's JSON on one `data:` line and repeat the event's name in it, so
/// the other lines have nothing new.
internal enum ServerSentEvent {
    private static let prefix = Data("data:".utf8)

    /// The JSON of a `data:` line; nil for any other line.
    internal static func json(in line: Data) -> Data? {
        return line.starts(with: Self.prefix) == true ? Data(line.dropFirst(Self.prefix.count)) : nil
    }
}
