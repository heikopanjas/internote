extension PopupListView.Row {
    /// The row of a note that was found.
    @MainActor
    internal init(note: NoteSummary) {
        self.init(makeView: { QueryResultView(note: note) }, spoken: QueryResultView.spoken(note))
    }
}
