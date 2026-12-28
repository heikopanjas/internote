/// The counts the sidebar shows next to each entry.
internal struct SidebarCounts: Equatable, Sendable {
    internal var all = 0
    internal var inbox = 0
    internal var contexts: [NameCount] = []
    internal var tags: [NameCount] = []
}
