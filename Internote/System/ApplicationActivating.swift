/// Brings the app to the front. `NSApplication` is the live activator.
@MainActor
internal protocol ApplicationActivating: AnyObject {
    func activate()
}
