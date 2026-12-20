import AppKit

/// The capture panel's reading font: the system serif design, New York, at the input size. The Typography settings replace
/// it once they are ported from Interdict.
internal enum CaptureFont {
    internal static let size: CGFloat = 20

    /// `design` turns the system font's descriptor into the serif one; replaceable in tests. The system font stands in when
    /// it can't.
    internal static func font(design: (NSFontDescriptor) -> NSFontDescriptor? = { $0.withDesign(.serif) }) -> NSFont {
        let system = NSFont.systemFont(ofSize: Self.size)
        return design(system.fontDescriptor).flatMap { NSFont(descriptor: $0, size: Self.size) } ?? system
    }
}
