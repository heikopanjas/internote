/// What the sidebar shows: the counts of its entries, and the notes under each entry.
internal struct SidebarContent: Equatable, Sendable {
    internal var counts = SidebarCounts()
    /// The notes each entry lists, newest first.
    internal var notes: [NoteFilter: [NoteSummary]] = [:]
    /// Whether a search narrows the notes: entries then count their matches and open to show them.
    internal var isSearching = false

    /// Every entry's filter, in sidebar order.
    internal var filters: [NoteFilter] {
        return [.all, .inbox] + self.counts.contexts.map { .context($0.key) } + self.counts.tags.map { .tag($0.key) }
    }
}
