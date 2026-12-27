import AppKit

/// The layout of a folded heading: its line, and after it a badge that says that something is hidden.
internal final class FoldedHeadingFragment: NSTextLayoutFragment {
    private static let gap: CGFloat = 8
    private static let dotSize: CGFloat = 3
    private static let dotSpacing: CGFloat = 3

    /// The badge's place after the last line, from the fragment's origin.
    internal var badge: CGRect {
        return self.textLineFragments.suffix(1).reduce(.zero) { _, line in
            let bounds = line.typographicBounds
            let height = min(bounds.height * 0.55, 14).rounded()
            let width = 3 * Self.dotSize + 2 * Self.dotSpacing + 10
            // Around the middle of the small letters, which the line's box isn't.
            let middle = bounds.minY + line.glyphOrigin.y - height * 0.45
            return CGRect(x: bounds.maxX + Self.gap, y: middle - height / 2, width: width, height: height)
        }
    }

    override internal var renderingSurfaceBounds: CGRect {
        return super.renderingSurfaceBounds.union(self.badge)
    }

    override internal func draw(at point: CGPoint, in context: CGContext) {
        super.draw(at: point, in: context)
        let badge = self.badge.offsetBy(dx: point.x, dy: point.y)
        context.saveGState()
        context.setFillColor(NSColor.quaternaryLabelColor.cgColor)
        context.addPath(CGPath(roundedRect: badge, cornerWidth: badge.height / 2, cornerHeight: badge.height / 2, transform: nil))
        context.fillPath()
        context.setFillColor(NSColor.secondaryLabelColor.cgColor)
        for index in 0 ..< 3 {
            let x = badge.midX + CGFloat(index - 1) * (Self.dotSize + Self.dotSpacing) - Self.dotSize / 2
            context.fillEllipse(in: CGRect(x: x, y: badge.midY - Self.dotSize / 2, width: Self.dotSize, height: Self.dotSize))
        }
        context.restoreGState()
    }
}
