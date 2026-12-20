import AppKit
import Testing

@testable import Internote

@MainActor
struct FolderChooserTests {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: true)
    let panel = FolderPanelStub()

    func choose() -> URL?? {
        var result: URL?? = .none
        self.panel.chooser.chooseFolder(for: self.window) { url in
            result = .some(url)
        }
        return result
    }

    @Test func livePanelChoosesOneFolderAndCanCreateFolders() throws {
        let panel = try #require(FolderChooser.live.makePanel() as? NSOpenPanel)
        #expect(panel.canChooseFiles == false)
        #expect(panel.canChooseDirectories == true)
        #expect(panel.canCreateDirectories == true)
        #expect(panel.allowsMultipleSelection == false)
        #expect(panel.prompt == "Choose")
        #expect(panel.message.isEmpty == false)
    }

    @Test func confirmedPanelReturnsTheFolder() {
        let folder = URL(filePath: "/tmp/Notes", directoryHint: .isDirectory)
        self.panel.choose(folder)
        #expect(self.choose() == .some(folder))
        #expect(self.panel.windows == [self.window])
    }

    @Test func cancelledPanelReturnsNil() {
        self.panel.url = URL(filePath: "/tmp/Notes", directoryHint: .isDirectory)
        #expect(self.choose() == .some(nil))
    }
}
