import Foundation
import Testing

@testable import Internote

@MainActor
struct AppInfoTests {
    @Test func readsTheAppBundle() {
        let info = AppInfo(bundle: .main)
        #expect(info.name == "Internote")
        #expect(info.version == Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(info.build.isEmpty == false)
        #expect(info.copyright == "Copyright © Heiko Panjas")
        #expect(info.versionLine == "Version \(info.version) (\(info.build))")
    }

    @Test func missingValuesReadAsEmpty() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundle = try #require(Bundle(url: folder))
        #expect(AppInfo(bundle: bundle) == AppInfo(name: "", version: "", build: "", copyright: ""))
    }

    @Test func bundleNameStandsInForTheDisplayName() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let contents = folder.appending(path: "Contents", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let plist: [String: String] = ["CFBundleName": "Fallback", "CFBundleIdentifier": "com.panjas.internote.\(UUID().uuidString)"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: contents.appending(path: "Info.plist"))
        let bundle = try #require(Bundle(url: folder))
        #expect(AppInfo(bundle: bundle).name == "Fallback")
    }
}
