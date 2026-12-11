import Foundation

/// The folder with what the phone keeps for offline use, one sub-folder per account. The app passes a folder inside Application Support
/// (or the App Group); it is excluded from backups, so health data does not reach iCloud.
public struct LocalStorage: Sendable {
    public let root: URL

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        Self.excludeFromBackup(root)
    }

    /// The account the phone was last signed in to: its diary opens without a network.
    public var activeAccount: String? { try? DiskFile<String>(root.appendingPathComponent("account.json")).load()?.value }
    func setActiveAccount(_ userID: String?) throws {
        let f = DiskFile<String>(root.appendingPathComponent("account.json"))
        if let userID { try f.save(userID, at: Date()) } else { f.remove() }
    }

    func folder(for userID: String) -> URL { accounts.appendingPathComponent(Self.safeName(userID), isDirectory: true) }
    private var accounts: URL { root.appendingPathComponent("accounts", isDirectory: true) }

    /// Accounts whose changes have not reached the server yet. Their folders survive a sign-in to another account.
    func hasUnsentChanges(_ userID: String) -> Bool {
        // When the file cannot be read now, it may hold something: keep it.
        guard let loaded = try? QueueFile(folder: folder(for: userID)).load() else { return true }
        return loaded.queue.map { !$0.operations.isEmpty || !$0.rejected.isEmpty } ?? false
    }
    /// Removes other accounts, except those with changes that were never sent.
    func removeOthers(than userID: String) {
        let keep = Self.safeName(userID)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: accounts.path)) ?? [] where name != keep && !hasUnsentChanges(name) {
            try? FileManager.default.removeItem(at: accounts.appendingPathComponent(name))
        }
    }
    /// Sign-out and account deletion: nothing of anyone stays.
    public func eraseAll() throws {
        for name in try FileManager.default.contentsOfDirectory(atPath: root.path) {
            try FileManager.default.removeItem(at: root.appendingPathComponent(name))
        }
    }

    /// Ids are UUIDs; anything else is turned into a name that cannot leave the folder.
    static func safeName(_ userID: String) -> String {
        let ok = !userID.isEmpty && userID.count <= 64 && userID.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        return ok ? userID.lowercased() : SHA256Digest.hex(userID)
    }

    private static func excludeFromBackup(_ url: URL) {
        #if canImport(Darwin)
        var u = url
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        #endif
    }
}

/// A value with the moment it came from the server.
public struct Cached<Value: Sendable>: Sendable {
    public var value: Value
    public var savedAt: Date
    public init(value: Value, savedAt: Date) { self.value = value; self.savedAt = savedAt }
}
extension Cached: Equatable where Value: Equatable {}

/// One JSON file: {"format": 1, "savedAt": ..., "value": ...}. Written whole under another name and then renamed, so a crash in the middle
/// leaves the old file. A file that cannot be read, or of another format, counts as missing.
struct DiskFile<Value: Codable & Sendable>: Sendable {
    /// Change it when an old file can no longer be read correctly. Added optional fields do not need it.
    static var format: Int { 1 }
    let url: URL
    init(_ url: URL) { self.url = url }

    private struct Header: Decodable { let format: Int }
    private struct Envelope: Codable { var format: Int; var savedAt: Date; var value: Value }
    /// The contents are no use: cut off, damaged or of another version. Any other error (a phone not unlocked since it was started)
    /// says nothing about the contents, and the file stays.
    struct Damaged: Error {}

    /// nil: there is no file.
    func load() throws -> Cached<Value>? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        guard (try? JSONDecoder().decode(Header.self, from: data))?.format == Self.format,
              let e = try? JSONDecoder().decode(Envelope.self, from: data) else { throw Damaged() }
        return Cached(value: e.value, savedAt: e.savedAt)
    }
    func save(_ value: Value, at date: Date) throws {
        let data = try JSONEncoder().encode(Envelope(format: Self.format, savedAt: date, value: value))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        // Readable in the background after the first unlock, encrypted before it.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }
    func remove() { try? FileManager.default.removeItem(at: url) }

    /// For the cache: what cannot be read is removed and loaded from the server again.
    func loadOrDiscard() -> Cached<Value>? {
        do { return try load() } catch {
            if error is Damaged { remove() }
            return nil
        }
    }
}

/// The queue of unsent changes exists only on this phone, so it has a second copy: the version before the last write.
/// Going back to it at worst sends something twice, which the server recognises by the id.
struct QueueFile: Sendable {
    private let main: DiskFile<PendingQueue>
    private let spare: DiskFile<PendingQueue>

    init(folder: URL) {
        main = DiskFile(folder.appendingPathComponent("queue.json"))
        spare = DiskFile(folder.appendingPathComponent("queue-previous.json"))
    }

    /// `recovered`: the main file was damaged, so the last change may be missing. The damaged file is kept as queue-damaged.json.
    /// Throws when the files cannot be read at this moment.
    func load() throws -> (queue: PendingQueue?, recovered: Bool) {
        func previous() throws -> PendingQueue? {
            do { return try spare.load()?.value } catch is DiskFile<PendingQueue>.Damaged { return nil }
        }
        do {
            if let q = try main.load() { return (q.value, false) }
        } catch is DiskFile<PendingQueue>.Damaged {
            let q = try previous()
            let aside = main.url.deletingLastPathComponent().appendingPathComponent("queue-damaged.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: main.url, to: aside)
            return (q, true)
        }
        return (try previous(), false)
    }
    func save(_ queue: PendingQueue, at date: Date) throws {
        // The spare is replaced only by a copy that was readable.
        if let current = try? main.load() { try? spare.save(current.value, at: current.savedAt) }
        try main.save(queue, at: date)
    }
}
