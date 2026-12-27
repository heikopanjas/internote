import OSLog

/// What the app logs for troubleshooting: names, counts, and times, never a note, a title, a question, an answer, or a key.
internal enum DiagnosticLog {
    /// Requests to AI providers and how they ended.
    internal static let providers = Logger(subsystem: "com.panjas.internote", category: "providers")
}
