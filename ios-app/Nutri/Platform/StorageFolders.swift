import Foundation
import NutriKit

/// Where the app keeps its files. The only file of Nutri/Platform that the widgets have too (project.yml).
///
/// Both folders are out of iCloud and computer backups (they hold data about health) and their files can be
/// read after the first unlock, so that the background refresh and the widgets work on a locked phone.
enum StorageFolders {
    static let appGroup = "group.lt.impulsera.nutri"

    /// The diary for offline use and the queue of unsent changes. Only the app reads it.
    static func diary() throws -> LocalStorage {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return try LocalStorage(root: protected(support.appendingPathComponent("Diary", isDirectory: true)))
    }

    /// The last snapshot: `NutriSession` writes it, the widgets read it. nil when the App Group is missing from the provisioning profile
    /// (README.md, "Signing"); the app works without it, the widgets are empty.
    static func snapshots() -> SnapshotStore? { shared().map(SnapshotStore.init(folder:)) }

    /// The folder the app shares with the widgets.
    static func shared() -> URL? {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return nil }
        return try? protected(group.appendingPathComponent("Library/Application Support/Nutri", isDirectory: true))
    }

    /// Makes the folder, sets the protection new files in it get, and takes it out of backups.
    static func protected(_ folder: URL) throws -> URL {
        let files = FileManager.default
        let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: protection)
        try files.setAttributes(protection, ofItemAtPath: folder.path)
        var url = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        return url
    }
}
