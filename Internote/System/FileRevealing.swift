import Foundation

/// Shows files in the Finder. `NSWorkspace` is the live one.
@MainActor
internal protocol FileRevealing: AnyObject {
    func activateFileViewerSelecting(_ fileURLs: [URL])
}
