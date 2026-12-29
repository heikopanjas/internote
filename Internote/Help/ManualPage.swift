/// A page of the manual.
internal struct ManualPage: Equatable, Identifiable {
    /// The name of its file, without the extension.
    internal let id: String
    internal let title: String
    /// The org source below the title.
    internal let body: String

    internal init(id: String, source: String) {
        self.id = id
        self.title = NoteKeywordLines(source).titles.last?.value ?? id
        self.body = String(decoding: source.utf8.dropFirst(NoteHeader.end(of: source)), as: UTF8.self)
    }
}
