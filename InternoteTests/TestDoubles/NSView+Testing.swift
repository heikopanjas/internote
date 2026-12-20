import AppKit

extension NSView {
    /// Every descendant view of the given type, depth first.
    func subviews<View: NSView>(of type: View.Type) -> [View] {
        return self.subviews.flatMap { subview -> [View] in
            let own = (subview as? View).map { [$0] } ?? []
            return own + subview.subviews(of: type)
        }
    }
}
