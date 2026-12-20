import AppKit

/// The reading font: the system serif design, New York. The Typography settings replace it once they are ported from
/// Interdict.
internal enum ReadingFont {
    /// The capture panel's text.
    internal static let inputSize: CGFloat = 20
    /// Note titles in the list.
    internal static let titleSize: CGFloat = 15

    /// `design` turns the system font's descriptor into the serif one; replaceable in tests. The system font stands in when
    /// it can't.
    internal static func font(
        size: CGFloat, weight: NSFont.Weight = .regular, design: (NSFontDescriptor) -> NSFontDescriptor? = { $0.withDesign(.serif) }
    ) -> NSFont {
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        return design(system.fontDescriptor).flatMap { NSFont(descriptor: $0, size: size) } ?? system
    }
}
