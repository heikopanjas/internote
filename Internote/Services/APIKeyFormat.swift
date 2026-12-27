import Foundation

/// How API keys are read from a field and shown.
internal enum APIKeyFormat {
    private static let mask = "••••"

    /// Without the white space that pasted keys often come with.
    internal static func normalized(_ key: String) -> String {
        return key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// At most the last four characters.
    internal static func masked(_ key: String) -> String {
        return key.count > 8 ? "\(Self.mask) \(key.suffix(4))" : Self.mask
    }
}
