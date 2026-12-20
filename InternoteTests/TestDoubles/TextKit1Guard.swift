import AppKit

/// Counts TextKit 1 fallbacks of any text view while it is alive. Text view tests expect the count to stay zero.
@MainActor
final class TextKit1Guard {
    private(set) var fallbackCount = 0
    private var observer: (any NSObjectProtocol)?

    init() {
        self.observer = NotificationCenter.default.addObserver(
            forName: NSTextView.willSwitchToNSLayoutManagerNotification, object: nil, queue: nil
        ) {
            [weak self] _ in
            MainActor.assumeIsolated {
                self?.fallbackCount += 1
            }
        }
    }

    isolated deinit {
        if let observer = self.observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
