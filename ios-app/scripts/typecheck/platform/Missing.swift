import Foundation
import CoreGraphics
// What Foundation on Linux lacks, as extensions inside the module that is being checked.
public struct FileProtectionType: Sendable { static let completeUntilFirstUserAuthentication = FileProtectionType() }
extension FileAttributeKey { static let protectionKey = FileAttributeKey("protection") }
extension URLResourceValues { var isExcludedFromBackup: Bool? { get { nil } set {} } }
extension FileManager { func containerURL(forSecurityApplicationGroupIdentifier: String) -> URL? { nil } }
extension String {
    init(localized: String) { self = localized }
    init(localized key: StaticString, defaultValue: String) { self = defaultValue }
}
