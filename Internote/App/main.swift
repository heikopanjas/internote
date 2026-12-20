import AppKit

// The delegate must outlive the run loop. NSApplication holds its delegate weakly, so this top-level constant owns it.
let delegate = AppDelegate(environment: .live())
let application = NSApplication.shared
application.delegate = delegate
application.run()
