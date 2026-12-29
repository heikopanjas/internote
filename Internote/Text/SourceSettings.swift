import AppKit

/// The look of a note's source, which ⌘. shows in place of the note: a monospaced family, a size, line spacing, paragraph
/// spacing, and character spacing.
internal struct SourceSettings: Equatable, Sendable {
    /// SF Mono, under the name `NotesFontProvider` reserves for it.
    internal static let systemMono = "System Mono"
    /// The family used where it is installed.
    internal static let preferredFamily = "Triplicate A Code"
    /// The size at the medium text size; the others scale it as for notes.
    internal static let baseSize: CGFloat = 13

    internal var fontFamily: String
    internal var textSize: TextSize = .medium
    internal var lineSpacing: LineSpacing = .normal
    internal var paragraphSpacing: ParagraphSpacingLevel = .normal
    internal var characterSpacing: CharacterSpacing = .normal
    /// The notes' one, chosen with the paper.
    internal var contrast: TextContrast = .normal

    /// Triplicate A Code where it is installed, else SF Mono, at the medium size and normal spacings.
    internal static func standard(families: [String] = SourceSettings.monospacedFamilies()) -> SourceSettings {
        return SourceSettings(fontFamily: families.contains(Self.preferredFamily) == true ? Self.preferredFamily : Self.systemMono)
    }

    /// SF Mono first, then every installed fixed-pitch family by name; families whose names start with a dot are the system's
    /// own and left out.
    internal static func monospacedFamilies(fontManager: NSFontManager = .shared) -> [String] {
        let families = fontManager.availableFontFamilies.filter { family in
            family.hasPrefix(".") == false && fontManager.font(withFamily: family, traits: [], weight: 5, size: Self.baseSize)?.isFixedPitch == true
        }
        return [Self.systemMono] + families.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    @MainActor
    internal var font: NSFont {
        return NotesFontProvider.shared.font(family: self.fontFamily, size: Double(Self.baseSize * self.textSize.scale))
    }

    /// The attributes of a line of source: the font, the text color, the character spacing, and the line spacing.
    @MainActor
    internal var attributes: [NSAttributedString.Key: Any] {
        return self.attributes(isBlank: false)
    }

    /// The space a blank line adds below itself: 6 points at the medium size and normal paragraph spacing, as between
    /// paragraphs of a note.
    internal var blankLineSpacing: CGFloat {
        return 6 * self.textSize.scale * self.paragraphSpacing.factor
    }

    /// Styles the lines `range` touches. Every line of source is a paragraph of the text view, so the paragraph spacing goes
    /// to blank lines, where paragraphs of a note end.
    @MainActor
    internal func style(_ text: NSMutableAttributedString, in range: NSRange) -> Void {
        let string = text.mutableString
        let region = string.paragraphRange(for: range)
        text.beginEditing()
        var location = region.location
        repeat {
            let line = string.paragraphRange(for: NSRange(location: location, length: 0))
            let isBlank = string.substring(with: line).trimmingCharacters(in: .newlines).isEmpty == true
            text.setAttributes(self.attributes(isBlank: isBlank), range: line)
            location = line.upperBound
        } while location < region.upperBound
        text.endEditing()
    }

    @MainActor
    private func attributes(isBlank: Bool) -> [NSAttributedString.Key: Any] {
        let font = self.font
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = self.lineSpacing.lineHeightMultiple
        paragraph.paragraphSpacing = isBlank == true ? self.blankLineSpacing : 0
        return [
            .font: font, .foregroundColor: self.contrast.textColor, .paragraphStyle: paragraph, .kern: self.characterSpacing.em * font.pointSize
        ]
    }
}
