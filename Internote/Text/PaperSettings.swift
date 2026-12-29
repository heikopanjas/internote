/// The paper tones of the window: one for all of it, or one each for the page, the title bar, and the sidebar.
internal struct PaperSettings: Equatable, Sendable {
    /// Whether the page's tone is everywhere.
    internal let isWholeWindow: Bool
    internal let page: PaperTone
    internal let titleBar: PaperTone
    internal let sidebar: PaperTone

    /// For the whole window the other two are the page's, so single areas start from what showed before.
    internal init(isWholeWindow: Bool = true, page: PaperTone = .white, titleBar: PaperTone = .white, sidebar: PaperTone = .white) {
        self.isWholeWindow = isWholeWindow
        self.page = page
        self.titleBar = isWholeWindow == true ? page : titleBar
        self.sidebar = isWholeWindow == true ? page : sidebar
    }
}
