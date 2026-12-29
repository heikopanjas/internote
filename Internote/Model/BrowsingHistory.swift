/// The way through notes, or through pages of the manual: the places before the current one and, after going back, the ones after it.
///
/// The current place isn't part of it, since it still changes. Two neighbors can be in the same note, after a link that leads to another part of it.
internal struct BrowsingHistory<Place: Identifiable & Equatable> {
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

    /// Takes the new step from `place` to another one. What was ahead is gone. With `isOnlyStep` it takes the place of a step in the same note or page.
    internal mutating func leave(_ place: Place, isOnlyStep: Bool = false) -> Void {
        if isOnlyStep == true, self.back.last?.id == place.id {
            self.back.removeLast()
        }
        self.add(place, .back)
        self.forward = []
    }

    /// Takes the next place out of one direction.
    internal mutating func take(_ direction: Direction) -> Place? {
        return self[direction].popLast()
    }

    /// Makes `place` the next one in a direction.
    internal mutating func add(_ place: Place, _ direction: Direction) -> Void {
        guard self[direction].last != place else {
            return
        }
        self[direction].append(place)
        self[direction].removeFirst(max(self[direction].count - Self.maximumCount, 0))
    }

    /// Leaves out a note or page that is gone, and one of two that are the same without it between them. `current` is the one that shows, which can't be
    /// the next one then either.
    internal mutating func forget(_ id: Place.ID, current: Place.ID?) -> Void {
        for direction in [Direction.back, .forward] {
            var places: [Place] = []
            var isGap = false
            for place in self[direction] {
                if place.id == id {
                    isGap = true
                }
                else {
                    if isGap == true, places.last?.id == place.id {
                        places.removeLast()
                    }
                    places.append(place)
                    isGap = false
                }
            }
            if isGap == true, let last = places.last, last.id == current {
                places.removeLast()
            }
            self[direction] = places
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
