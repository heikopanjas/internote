@testable import Internote

/// Keeps every library event in order.
@MainActor
final class EventRecorder {
    private(set) var events: [LibraryEvent] = []

    func record(_ event: LibraryEvent) {
        self.events.append(event)
    }
}
