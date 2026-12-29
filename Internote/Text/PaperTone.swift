import AppKit

/// The color of the paper notes are on. White is the look the title bar was matched to Rex with; the others are the same steps on another
/// ground. There are no dark ones: the app is always light.
internal enum PaperTone: String, CaseIterable, Sendable {
    case white
    case eggshell
    case ivory
    case sepia
    case blue
    case gray

    internal var displayName: String {
        switch self {
            case .white:
                return String(localized: "White")
            case .eggshell:
                return String(localized: "Eggshell")
            case .ivory:
                return String(localized: "Ivory")
            case .sepia:
                return String(localized: "Sepia")
            case .blue:
                return String(localized: "Blue")
            case .gray:
                return String(localized: "Gray")
        }
    }

    /// Behind a note's text and title, and in the active tab.
    internal var page: NSColor {
        switch self {
            case .white:
                return .textBackgroundColor
            case .eggshell:
                return Self.color(0xF8F6F0)
            case .ivory:
                return Self.color(0xFBF8EE)
            case .sepia:
                return Self.color(0xF6ECD8)
            case .blue:
                return Self.color(0xE7EEFD)
            case .gray:
                return Self.color(0xEFEFEF)
        }
    }

    internal var titleBar: NSColor {
        switch self {
            case .white:
                return Self.color(0xF8F8F8)
            case .eggshell:
                return Self.color(0xF1EEE6)
            case .ivory:
                return Self.color(0xF5F1E4)
            case .sepia:
                return Self.color(0xEFE3CB)
            case .blue:
                return Self.color(0xDEE7F9)
            case .gray:
                return Self.color(0xE6E6E6)
        }
    }

    /// The hairline below the title bar.
    internal var hairline: NSColor {
        switch self {
            case .white:
                return Self.color(0xE7E7E7)
            case .eggshell:
                return Self.color(0xE0DCD1)
            case .ivory:
                return Self.color(0xE4DFCF)
            case .sepia:
                return Self.color(0xDCCFB3)
            case .blue:
                return Self.color(0xCAD5EC)
            case .gray:
                return Self.color(0xD3D3D3)
        }
    }

    /// Behind the tabs, and an inactive one under the pointer.
    internal var tabTrack: NSColor {
        switch self {
            case .white:
                return Self.color(0xEEEEEE)
            case .eggshell:
                return Self.color(0xE7E3D9)
            case .ivory:
                return Self.color(0xEBE6D6)
            case .sepia:
                return Self.color(0xE5D8BC)
            case .blue:
                return Self.color(0xD2DDF3)
            case .gray:
                return Self.color(0xDADADA)
        }
    }

    /// Around the active tab; in white between Rex's #E3E3E3 at the top and #DFDFDF at the bottom.
    internal var tabEdge: NSColor {
        switch self {
            case .white:
                return Self.color(0xE2E2E2)
            case .eggshell:
                return Self.color(0xDBD6CA)
            case .ivory:
                return Self.color(0xDFD9C7)
            case .sepia:
                return Self.color(0xD8CAAB)
            case .blue:
                return Self.color(0xC3CFE8)
            case .gray:
                return Self.color(0xCDCDCD)
        }
    }

    /// Nil for the system's sidebar material.
    internal var sidebar: NSColor? {
        switch self {
            case .white:
                return nil
            case .eggshell:
                return Self.color(0xECE8DF)
            case .ivory:
                return Self.color(0xF0EBDC)
            case .sepia:
                return Self.color(0xE9DCC2)
            case .blue:
                return Self.color(0xD8E2F6)
            case .gray:
                return Self.color(0xDFDFDF)
        }
    }

    /// An opaque sRGB color, so the title bar matches Rex's to the pixel.
    internal static func color(_ hex: Int) -> NSColor {
        let parts = [16, 8, 0].map { CGFloat((hex >> $0) & 0xFF) / 255 }
        return NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)
    }
}
