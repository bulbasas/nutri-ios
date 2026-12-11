// What Foundation on Linux lacks, for scripts/typecheck/check.sh. Every checked file gets it without an import.
@_exported import Foundation

extension String {
    /// As in Foundation: only a literal, so that Xcode can find the key. `String(localized: variable)` does not compile.
    public struct LocalizationValue: Equatable, ExpressibleByStringInterpolation, Sendable {
        // The text itself, in English: the tests that run on Linux see what the app would say.
        var text = ""
        public init(stringLiteral value: String) { text = value }
        public init(_ value: String) { text = value }
        public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
        public struct StringInterpolation: StringInterpolationProtocol {
            var text = ""
            public init(literalCapacity: Int, interpolationCount: Int) {}
            public mutating func appendLiteral(_ literal: String) { text += literal }
            public mutating func appendInterpolation(_ string: String) { text += string }
            public mutating func appendInterpolation(_ number: Int) { text += String(number) }
            public mutating func appendInterpolation(_ resource: LocalizedStringResource) {}
            public mutating func appendInterpolation<F: FormatStyle>(_ value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { text += format.format(value) }
        }
    }
    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) { self = keyAndValue.text }
    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) { self = defaultValue.text }
    @_disfavoredOverload public init(localized resource: LocalizedStringResource) { self = resource.text }
}
public struct LocalizedStringResource: Equatable, ExpressibleByStringInterpolation, Sendable {
    public typealias StringInterpolation = String.LocalizationValue.StringInterpolation
    var text = ""
    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, comment: StaticString? = nil) { text = keyAndValue.text }
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, comment: StaticString? = nil) { text = defaultValue.text }
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
    public var locale: Locale { get { .current } set {} }
}
extension FileManager { public func containerURL(forSecurityApplicationGroupIdentifier: String) -> URL? { nil } }
extension NotificationCenter { public struct Publisher {}; public func publisher(for: Notification.Name, object: AnyObject? = nil) -> Publisher { Publisher() } }
