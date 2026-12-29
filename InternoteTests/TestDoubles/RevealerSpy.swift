import Foundation

@testable import Internote

/// Records the files that would show in the Finder.
@MainActor
final class RevealerSpy: FileRevealing {
    private(set) var revealed: [URL] = []

    func activateFileViewerSelecting(_ fileURLs: [URL]) {
        self.revealed += fileURLs
    }
}
