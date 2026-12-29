/// The way through notes, or through pages of the manual: the places before the current one and, after going back, the ones after it.
///
/// The current place isn't part of it, since it still changes. No two neighbors are the same note or page, so each step shows another one.
internal struct BrowsingHistory<Place: Identifiable> {
    internal enum Direction {
        case back
        case forward

        internal var opposite: Direction {
            return self == .back ? .forward : .back
        }
    }

    /// More steps than anyone goes back.
    internal static var maximumCount: Int {
        return 100
    }

    /// The nearest place is the last one, in both.
    private var back: [Place] = []
    private var forward: [Place] = []

    internal func canGo(_ direction: Direction) -> Bool {
        return self[direction].isEmpty == false
    }

    /// Takes the new step from `place` to another one. What was ahead is gone.
    internal mutating func leave(_ place: Place) -> Void {
        self.add(place, .back)
        self.forward = []
    }

    /// Takes the next place out of one direction.
    internal mutating func take(_ direction: Direction) -> Place? {
        return self[direction].popLast()
    }

    /// Makes `place` the next one in a direction.
    internal mutating func add(_ place: Place, _ direction: Direction) -> Void {
        if self[direction].last?.id == place.id {
            self[direction].removeLast()
        }
        self[direction].append(place)
        self[direction].removeFirst(max(self[direction].count - Self.maximumCount, 0))
    }

    /// Leaves out a place that is gone. `current` is the one that shows, which can't be the next one either.
    internal mutating func forget(_ id: Place.ID, current: Place.ID?) -> Void {
        for direction in [Direction.back, .forward] {
            self[direction] = self[direction].reduce(into: []) { places, place in
                if place.id != id, place.id != places.last?.id {
                    places.append(place)
                }
            }
            if let last = self[direction].last, last.id == current {
                self[direction].removeLast()
            }
        }
    }

    private subscript(_ direction: Direction) -> [Place] {
        get {
            return direction == .back ? self.back : self.forward
        }
        set {
            if direction == .back {
                self.back = newValue
            }
            else {
                self.forward = newValue
            }
        }
    }
}
