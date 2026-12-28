/// JSON as it is, for what goes back to a provider exactly as it came.
///
/// Its names stay as they are written, also with coders that convert names between camel case and underscores.
internal enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case integer(Int)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// The value with this name; nil when there is none, or when this is no object.
    internal subscript(name: String) -> JSONValue? {
        guard case .object(let values) = self else {
            return nil
        }
        return values[name]
    }

    internal var text: String? {
        guard case .string(let text) = self else {
            return nil
        }
        return text
    }
}

extension JSONValue: Codable {
    internal init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() == true {
            self = .null
        }
        else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        }
        else if let value = try? container.decode(Int.self) {
            self = .integer(value)
        }
        else if let value = try? container.decode(Double.self) {
            self = .number(value)
        }
        else if let value = try? container.decode(String.self) {
            self = .string(value)
        }
        else if let values = try? container.decode([JSONValue].self) {
            self = .array(values)
        }
        else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    internal func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
            case .null:
                try container.encodeNil()
            case .bool(let value):
                try container.encode(value)
            case .integer(let value):
                try container.encode(value)
            case .number(let value):
                try container.encode(value)
            case .string(let value):
                try container.encode(value)
            case .array(let values):
                try container.encode(values)
            case .object(let values):
                try container.encode(values)
        }
    }
}

extension JSONValue: ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    internal init(stringLiteral value: String) {
        self = .string(value)
    }

    internal init(booleanLiteral value: Bool) {
        self = .bool(value)
    }

    internal init(arrayLiteral elements: JSONValue...) {
        self = .array(elements)
    }

    internal init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}
