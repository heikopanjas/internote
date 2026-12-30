extension String {
    /// Whether both texts have the same bytes. `==` isn't enough for a note's source: it also holds for two spellings of a character, such as
    /// `é` as one scalar or as two, which are other bytes in the file and other places in the text. Names and titles are compared with `==`.
    internal func isIdentical(to other: String) -> Bool {
        return Array(self.utf8) == Array(other.utf8)
    }
}
