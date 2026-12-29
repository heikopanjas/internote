/// What the interface shows of a note's properties, and where, as chosen in the settings.
internal struct PropertiesDisplay: Equatable, Sendable {
    /// What counts for notes without a sharing of their own.
    internal var standardSharing = NoteSharing.protected
    /// The places that differ from the standard ones.
    private var places: [NoteProperty: PropertyPlace] = [:]

    /// `places` are those that were chosen; every other property has its standard place.
    internal init(standardSharing: NoteSharing = .protected, places: [NoteProperty: PropertyPlace] = [:]) {
        self.standardSharing = standardSharing
        for (property, place) in places {
            self[property] = place
        }
    }

    internal subscript(property: NoteProperty) -> PropertyPlace {
        get {
            return self.places[property] ?? Self.standardPlace(of: property)
        }
        set {
            self.places[property] = newValue == Self.standardPlace(of: property) ? nil : newValue
        }
    }

    /// Contexts and tags are below the title, where they are typed; everything else is in the popup.
    private static func standardPlace(of property: NoteProperty) -> PropertyPlace {
        return property == .mentions ? .header : .popup
    }
}
