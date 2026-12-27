import Foundation

/// The name, version, and copyright that the About tab shows, read from the app bundle.
internal struct AppInfo: Equatable, Sendable {
    internal let name: String
    internal let version: String
    internal let build: String
    internal let copyright: String

    internal init(name: String, version: String, build: String, copyright: String) {
        self.name = name
        self.version = version
        self.build = build
        self.copyright = copyright
    }

    internal init(bundle: Bundle) {
        let value = { (key: String) -> String? in
            return bundle.object(forInfoDictionaryKey: key) as? String
        }
        self.name = value("CFBundleDisplayName") ?? value("CFBundleName") ?? ""
        self.version = value("CFBundleShortVersionString") ?? ""
        self.build = value("CFBundleVersion") ?? ""
        self.copyright = value("NSHumanReadableCopyright") ?? ""
    }

    internal var versionLine: String {
        return String(localized: "Version \(self.version) (\(self.build))")
    }
}
