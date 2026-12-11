// A stub for checking types without a Mac: only what Nutri/Platform, Nutri/Intents and the widgets use, written by hand from the declarations in
// Apple's documentation (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
// What Foundation on Linux does not have and other frameworks need.
@_exported import Foundation
public struct LocalizedStringResource: ExpressibleByStringInterpolation, Equatable, Sendable {
    public struct Value: ExpressibleByStringInterpolation, Sendable { public init(stringLiteral value: String) {} }
    public var key: String
    public init(stringLiteral value: String) { key = value }
    public init(_ key: StaticString, defaultValue: Value, table: String? = nil, locale: Locale = .current, comment: StaticString? = nil) { self.key = "\(key)" }
}
