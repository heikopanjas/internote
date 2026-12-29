@testable import Internote

extension PropertyLineView {
    /// The text with ordinary spaces.
    var shownText: String {
        return self.label.stringValue.replacing("\u{A0}", with: " ")
    }
}
