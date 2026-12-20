/// Quits the app. `NSApplication` is the live terminator.
@MainActor
internal protocol ApplicationTerminating: AnyObject {
    func terminate(_ sender: Any?)
}
