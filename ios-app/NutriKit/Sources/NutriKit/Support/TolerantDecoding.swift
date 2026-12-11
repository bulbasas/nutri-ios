import Foundation

// The server may send fields and enum values this version does not know yet, and Postgres numbers arrive as numbers or as strings:
// neither may break a screen. What a screen cannot do without (an id, the list itself) is still required.

/// Any JSON. Used for request bodies, where an explicit null ("take it off") differs from a missing field.
enum JSONValue: Codable, Sendable, Equatable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v):
            // Whole numbers go out as integers: some fields are integers on the server.
            if v == v.rounded(), abs(v) < 1e15 { try c.encode(Int64(v)) } else { try c.encode(v) }
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }

    static func optional(_ v: Double?) -> JSONValue { v.map(JSONValue.number) ?? .null }
    static func optional(_ v: String?) -> JSONValue { v.map(JSONValue.string) ?? .null }
}

struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { stringValue = String(intValue); self.intValue = intValue }
}

/// One element of a list: a broken one is skipped, the rest of the list stays.
private struct Maybe<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

extension KeyedDecodingContainer {
    /// A finite number, sent as a number or as a string; anything else is unknown (nil), never 0.
    func number(_ key: Key) -> Double? {
        if let v = try? decode(Double.self, forKey: key) { return v.isFinite ? v : nil }
        if let s = try? decode(String.self, forKey: key), let v = Double(s.trimmingCharacters(in: .whitespaces)), v.isFinite { return v }
        return nil
    }
    func int(_ key: Key) -> Int? {
        guard let v = number(key), abs(v) < 1e15 else { return nil }
        return Int(v.rounded())
    }
    /// Text; a number (for example a bigint id) is turned into text.
    func text(_ key: Key) -> String? {
        if let s = try? decode(String.self, forKey: key) { return s }
        if let i = try? decode(Int64.self, forKey: key) { return String(i) }
        return nil
    }
    func flag(_ key: Key) -> Bool? { try? decode(Bool.self, forKey: key) }
    func moment(_ key: Key) -> Date? { text(key).flatMap(Timestamp.parse) }
    /// nil when the field is missing, null or not readable as T.
    func maybe<T: Decodable>(_ key: Key, _ type: T.Type = T.self) -> T? { (try? decodeIfPresent(T.self, forKey: key)) ?? nil }
    func list<T: Decodable>(_ key: Key, _ type: T.Type = T.self) -> [T] { (try? requiredList(key, T.self)) ?? [] }
    func requiredList<T: Decodable>(_ key: Key, _ type: T.Type = T.self) throws -> [T] {
        try decode([Maybe<T>].self, forKey: key).compactMap(\.value)
    }
    func requiredText(_ key: Key) throws -> String {
        guard let s = text(key) else {
            throw DecodingError.keyNotFound(key, .init(codingPath: codingPath, debugDescription: "text expected"))
        }
        return s
    }
}

extension KeyedEncodingContainer {
    mutating func encodeMoment(_ date: Date?, _ key: Key) throws { try encodeIfPresent(date.map(Timestamp.string), forKey: key) }
}

/// A value of a set that may grow on the server: known ones are static members, an unknown one is kept as it came.
/// Compare with `==` or `switch` with a `default`.
public protocol OpenValue: RawRepresentable, Codable, Hashable, Sendable where RawValue == String {
    init(rawValue: String)
}
