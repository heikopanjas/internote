import AppKit

// The delegate must outlive the run loop. NSApplication holds its delegate weakly, so this top-level constant owns it.
let delegate = AppDelegate(environment: .live())
let application = NSApplication.shared
// XCTest launches the app as the unit tests' host. The tests build their own delegates with test doubles, so the host runs
// without one: it never opens the user's notes folder, index, or recovery journals. This is the one test-only branch.
application.delegate = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil ? delegate : nil
application.run()
