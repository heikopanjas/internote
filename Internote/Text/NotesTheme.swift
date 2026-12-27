import IntertextStyle

/// The Intertext theme of the Typography settings: the plan's rules, with `s` the text size's scale and `p` the paragraph
/// spacing's factor, which grows with the text size. Sizes reuse Interdict's: 20 for input, 17 for translations, 15 for explanations.
internal enum NotesTheme {
    /// Lists nest this deep with their own indent; deeper lists keep the last one.
    internal static let maximumListDepth = 8

    internal static func make(from settings: TypographySettings) -> Theme {
        let s = settings.scale
        let p = settings.paragraphSpacingFactor
        let weight = settings.customFont?.weight ?? .regular
        let strong = Self.strongWeight(beside: weight)
        var rules = [
            StyleRule(
                selector: .document,
                textStyle: TextStyleOverrides(
                    fontFamily: settings.fontFamily, fontSize: 15 * s, fontWeight: weight,
                    lineHeight: .multiple(settings.lines.multiple), tracking: settings.characterSpacingFraction * 15 * s,
                    numberStyle: settings.figures.numberStyle, ligatures: settings.ligatures, italic: settings.customFont?.isItalic)),
            StyleRule(
                selector: .paragraph,
                blockStyle: BlockStyleOverrides(
                    marginBefore: settings.paragraphs.before * settings.pointSize, marginAfter: 6 * p, alignment: settings.alignment.textAlignment,
                    hyphenation: settings.hyphenation)),
            StyleRule(
                selector: .heading(level: 1), textStyle: TextStyleOverrides(fontSize: 20 * s, fontWeight: strong),
                blockStyle: BlockStyleOverrides(marginBefore: 20 * p, marginAfter: 6 * p)),
            StyleRule(
                selector: .heading(level: 2), textStyle: TextStyleOverrides(fontSize: 17 * s, fontWeight: strong),
                blockStyle: BlockStyleOverrides(marginBefore: 16 * p, marginAfter: 4 * p))
        ]
        // The stars are hidden, so each level looks different.
        for (level, size, italic) in [(3, 15.0, false), (4, 15.0, true), (5, 13.0, false), (6, 13.0, true)] {
            rules.append(
                StyleRule(
                    selector: .heading(level: level), textStyle: TextStyleOverrides(fontSize: size * s, fontWeight: strong, italic: italic),
                    blockStyle: BlockStyleOverrides(marginBefore: 12 * p, marginAfter: 4 * p)))
        }
        for depth in 1 ... Self.maximumListDepth {
            rules.append(StyleRule(selector: .list(depth: depth), blockStyle: BlockStyleOverrides(marginAfter: 4 * p, indent: 24 * Double(depth))))
        }
        rules += [
            StyleRule(selector: .strong, textStyle: TextStyleOverrides(fontWeight: strong)),
            StyleRule(selector: .emphasis, textStyle: TextStyleOverrides(italic: true)),
            StyleRule(selector: .underline, textStyle: TextStyleOverrides(underline: true)),
            StyleRule(selector: .strikethrough, textStyle: TextStyleOverrides(strikethrough: true)),
            StyleRule(
                selector: .codeBlock,
                textStyle: TextStyleOverrides(
                    fontFamily: "System Mono", fontSize: 13 * s, lineHeight: .multiple(1.2), tracking: 0, numberStyle: .lining, ligatures: false),
                blockStyle: BlockStyleOverrides(marginBefore: 6 * p, marginAfter: 6 * p, alignment: .natural, hyphenation: false)),
            StyleRule(selector: .inlineCode, textStyle: TextStyleOverrides(fontFamily: "System Mono", fontSize: 13 * s, tracking: 0, ligatures: false)),
            StyleRule(selector: .orgTodoKeyword("TODO"), textStyle: Self.keyword(s)),
            StyleRule(selector: .orgTodoKeyword("DONE"), textStyle: Self.keyword(s)),
            StyleRule(
                selector: .orgPropertyDrawer, textStyle: TextStyleOverrides(fontFamily: "System Mono", fontSize: 11 * s),
                blockStyle: BlockStyleOverrides(marginAfter: 6 * p))
        ]
        return Theme(rules: rules)
    }

    /// The weight of headings and bold text, which stands out from the ordinary text beside it.
    private static func strongWeight(beside weight: FontWeight) -> FontWeight {
        switch weight {
            case .ultraLight, .thin, .light, .regular:
                return .semibold
            case .medium:
                return .bold
            case .semibold:
                return .heavy
            case .bold, .heavy, .black:
                return .black
        }
    }

    private static func keyword(_ scale: Double) -> TextStyleOverrides {
        return TextStyleOverrides(fontFamily: "System", fontSize: 11 * scale, fontWeight: .semibold, tracking: 0.6)
    }

    /// The text style of a heading's TODO keyword, from the theme's keyword rules over the heading's style. Themes can't
    /// select the keyword themselves, since it has no node of its own.
    internal static func keywordStyle(_ keyword: String, in theme: Theme, heading: TextStyle) -> TextStyle {
        return theme.rules.filter { $0.selector == .orgTodoKeyword(keyword) }.reduce(heading) { $1.textStyle.applied(to: $0) }
    }
}
