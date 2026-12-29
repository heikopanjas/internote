import Foundation

extension NoteProperties {
    /// The dates, the file, and the size as a line has them, those of `shown` in their order and without the ones that aren't known. The
    /// spaces in each are no-break ones, so a line only breaks between two.
    internal func lineTexts(of shown: Set<NoteProperty>, values: NotePropertyValues?) -> [String] {
        let date = { (date: Date) in date.formatted(date: .abbreviated, time: .shortened) }
        let texts: [(property: NoteProperty, text: String?)] = [
            (.created, (self.created ?? values?.created).map { String(localized: "Created \(date($0))") }),
            (.modified, (values?.modified).map { String(localized: "Modified \(date($0))") }), (.file, self.file?.url.lastPathComponent),
            (.size, values?.size.wordsText)
        ]
        return texts.filter { shown.contains($0.property) }.compactMap { $0.text?.replacing(" ", with: "\u{A0}") }
    }
}
