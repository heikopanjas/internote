import AppKit

let application = NSApplication.shared
// XCTest launches the app as the unit tests' host. The tests build their own delegates with test doubles, so the host makes
// none: it never opens the user's notes folder, index, or recovery records. This is the one test-only branch.
//
// The delegate must outlive the run loop. NSApplication holds its delegate weakly, so this top-level constant owns it.
let delegate = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil ? AppDelegate(environment: .live()) : nil
application.delegate = delegate
application.run()
