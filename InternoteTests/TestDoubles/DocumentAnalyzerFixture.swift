import Foundation
import IntertextCore
import IntertextPresentation
import IntertextStyle
import IntertextText

/// Presentation snapshots of org sources, for tests that style text without a library.
enum DocumentAnalyzerFixture {
    static func snapshot(_ source: String, theme: Theme) -> PresentationSnapshot {
        let document = SourceDocument(identity: SourceIdentity(uri: URL(filePath: "/fixture.org"), format: .org, language: nil), text: TextSnapshot(source))
        return DocumentAnalyzer(theme: theme).analyze(document)
    }
}
