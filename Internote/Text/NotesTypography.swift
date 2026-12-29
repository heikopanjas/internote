import AppKit
import CoreText
import IntertextPresentation
import IntertextStyle

/// Turns Intertext's resolved styles into AppKit attributes, as Interdict's `Typography.attributes(for:)` does for its roles.
///
/// Colors stay in the app: body text has the color of the chosen contrast, links are `controlAccentColor`, and raw source is `secondaryLabelColor`.
@MainActor
internal struct NotesTypography {
    internal static let languageAttribute = NSAttributedString.Key(kCTLanguageAttributeName as String)

    internal let fonts: NotesFontProvider
    private let textColor: NSColor

    internal init(fonts: NotesFontProvider = .shared, contrast: TextContrast = .normal) {
        self.fonts = fonts
        self.textColor = contrast.textColor
    }

    internal func font(_ style: TextStyle) -> NSFont {
        return self.fonts.font(family: style.fontFamily, size: style.fontSize, weight: style.fontWeight, figures: style.numberStyle, italic: style.italic)
    }

    /// How far text leans when its family has no italic face.
    internal static let fallbackObliqueness: CGFloat = 0.2

    /// The attributes of a run in a block. `language` is the note's `#+LANGUAGE:`, so hyphenation follows it.
    internal func attributes(for run: PresentationRun, in block: PresentationBlock, language: String?) -> [NSAttributedString.Key: Any] {
        var attributes = self.attributes(text: run.textStyle, block: block.blockStyle, language: language)
        for decoration in run.decorations {
            switch decoration {
                case .link:
                    attributes[.foregroundColor] = NSColor.controlAccentColor
                case .raw:
                    attributes[.foregroundColor] = NSColor.secondaryLabelColor
                case .code, .image:
                    break
            }
        }
        return attributes
    }

    /// The attributes of text in a text style inside a block style.
    internal func attributes(text style: TextStyle, block: BlockStyle, language: String?) -> [NSAttributedString.Key: Any] {
        let font = self.font(style)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: self.textColor, .ligature: style.ligatures == true ? 1 : 0,
            .paragraphStyle: Self.paragraphStyle(block, text: style)
        ]
        if style.italic == true, NotesFontProvider.isItalic(font) == false {
            attributes[.obliqueness] = Self.fallbackObliqueness
        }
        if style.underline == true {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        if style.strikethrough == true {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        if style.tracking != 0 {
            attributes[.kern] = style.tracking
        }
        if let language = language {
            attributes[Self.languageAttribute] = language
        }
        return attributes
    }

    internal static func paragraphStyle(_ block: BlockStyle, text: TextStyle) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        switch text.lineHeight {
            case .multiple(let multiple):
                style.lineHeightMultiple = CGFloat(multiple)
            case .fixed(let height):
                style.minimumLineHeight = CGFloat(height)
                style.maximumLineHeight = CGFloat(height)
        }
        style.paragraphSpacingBefore = CGFloat(block.marginBefore)
        style.paragraphSpacing = CGFloat(block.marginAfter)
        style.headIndent = CGFloat(block.indent)
        style.firstLineHeadIndent = CGFloat(block.indent)
        style.alignment = block.alignment == .justified ? .justified : .natural
        style.hyphenationFactor = block.hyphenation == true ? 1 : 0
        return style
    }
}
