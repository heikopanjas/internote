import Foundation

/// The bullet the items of a list without numbers show; the note's file keeps the `-`, `+`, or `*` it was written with.
internal enum BulletStyle: String, CaseIterable, Sendable {
    case bullet
    case circle
    case square
    case triangle
    case dash
    case byLevel = "by-level"
    case asTyped = "as-typed"

    /// The bullets of `byLevel`, from the outermost list on; deeper lists start over.
    private static let levels: [BulletStyle] = [.bullet, .circle, .square]

    internal var displayName: String {
        switch self {
            case .bullet:
                return String(localized: "• Bullet")
            case .circle:
                return String(localized: "◦ Circle")
            case .square:
                return String(localized: "▪ Square")
            case .triangle:
                return String(localized: "‣ Triangle")
            case .dash:
                return String(localized: "– Dash")
            case .byLevel:
                return String(localized: "• ◦ ▪ By Level")
            case .asTyped:
                return String(localized: "As Typed")
        }
    }

    /// The bullet of a list nested this deep, from 1; nil for the character in the text.
    internal func character(depth: Int) -> String? {
        switch self {
            case .bullet:
                return "•"
            case .circle:
                return "◦"
            case .square:
                return "▪"
            case .triangle:
                return "‣"
            case .dash:
                return "–"
            case .byLevel:
                return Self.levels[max(depth - 1, 0) % Self.levels.count].character(depth: depth)
            case .asTyped:
                return nil
        }
    }
}
