import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Hashable {
    case en, ru, lt
    public init(from decoder: Decoder) throws {
        self = AppLanguage(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .en
    }
    /// The first language of the list the app has ("lt-LT" counts as lt), else English.
    public init(preferred: [String]) {
        self = preferred.lazy.compactMap { AppLanguage(rawValue: String($0.lowercased().prefix { $0 != "-" && $0 != "_" })) }.first ?? .en
    }
}

/// "1.2.10": compared by numbers, so 1.10 is newer than 1.9.
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let parts: [Int]
    public init?(_ text: String) {
        let p = text.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !p.isEmpty, !p.contains(nil), !p.contains(where: { $0! < 0 }) else { return nil }
        var n = p.compactMap { $0 }
        while n.count > 1, n.last == 0 { n.removeLast() }
        parts = n
    }
    public var description: String { parts.map(String.init).joined(separator: ".") }
    public static func < (a: AppVersion, b: AppVersion) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// What the app needs before sign-in (GET /config).
public struct ServerConfig: Codable, Hashable, Sendable {
    public var version: String
    /// The address for the person's own AI (Claude, ChatGPT).
    public var mcpURL: String
    public var contactEmail: String
    public var google: Bool
    public var apple: Bool
    /// Anyone may create an account; otherwise by invitation only.
    public var openSignup: Bool
    /// Below this version the app asks to be updated; nil: any version works.
    public var minIOSVersion: String?

    public init(version: String, mcpURL: String, contactEmail: String = "", google: Bool = false, apple: Bool = false, openSignup: Bool = false,
                minIOSVersion: String? = nil) {
        self.version = version; self.mcpURL = mcpURL; self.contactEmail = contactEmail; self.google = google; self.apple = apple
        self.openSignup = openSignup; self.minIOSVersion = minIOSVersion
    }
    enum CodingKeys: String, CodingKey {
        case version, mcpURL = "mcpUrl", contactEmail, google, apple, openSignup, minIOSVersion = "min_ios"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.requiredText(.version)
        mcpURL = c.text(.mcpURL) ?? ""
        contactEmail = c.text(.contactEmail) ?? ""
        google = c.flag(.google) ?? false
        apple = c.flag(.apple) ?? false
        openSignup = c.flag(.openSignup) ?? false
        minIOSVersion = c.text(.minIOSVersion)
    }

    /// Google can be linked to an open account and unlinked: since 0.6.0. An older server does not know these addresses.
    public var linksGoogle: Bool {
        guard google, let version = AppVersion(version), let first = AppVersion("0.6.0") else { return false }
        return version >= first
    }

    /// A version either side cannot read never locks the person out.
    public func requiresUpdate(appVersion: String) -> Bool {
        guard let min = minIOSVersion.flatMap(AppVersion.init), let mine = AppVersion(appVersion) else { return false }
        return mine < min
    }
}

public enum Sex: String, Codable, Sendable, Hashable, CaseIterable { case male = "m", female = "f" }

public struct UserProfile: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var email: String
    /// "owner" or "user".
    public var role: String
    /// The server names the foods of its catalogue in it: in the day, the recent foods, the search and the recipes. The iPhone app keeps it
    /// equal to its own language with `ProfileChange(language:)`; the site shows itself in it.
    public var language: AppLanguage
    /// Decides which day is today and which meal is on.
    public var timeZoneID: String
    public var sex: Sex?
    public var birthYear: Int?
    public var heightCm: Double?
    public var activity: Double?
    public var goalWeightKg: Double?
    public var googleLinked: Bool
    public var appleLinked: Bool
    public var createdAt: Date?
    // The consent screen: when each mark was given.
    public var adultConfirmedAt: Date?
    public var termsAcceptedAt: Date?
    public var termsVersion: String?
    public var healthConsentAt: Date?
    public var healthConsentRevokedAt: Date?

    public init(id: String, email: String, role: String = "user", language: AppLanguage = .en, timeZoneID: String = "Europe/Vilnius",
                sex: Sex? = nil, birthYear: Int? = nil, heightCm: Double? = nil, activity: Double? = nil, goalWeightKg: Double? = nil,
                googleLinked: Bool = false, appleLinked: Bool = false) {
        self.id = id; self.email = email; self.role = role; self.language = language; self.timeZoneID = timeZoneID; self.sex = sex
        self.birthYear = birthYear; self.heightCm = heightCm; self.activity = activity; self.goalWeightKg = goalWeightKg
        self.googleLinked = googleLinked; self.appleLinked = appleLinked
    }

    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    enum CodingKeys: String, CodingKey {
        case id, email, role, language = "locale", timeZoneID = "timezone", sex, birthYear = "birth_year", heightCm = "height_cm", activity
        case goalWeightKg = "goal_weight_kg", googleLinked = "google_linked", appleLinked = "apple_linked", createdAt = "created_at"
        case adultConfirmedAt = "adult_confirmed_at", termsAcceptedAt = "terms_accepted_at", termsVersion = "terms_version"
        case healthConsentAt = "health_consent_at", healthConsentRevokedAt = "health_consent_revoked_at"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        email = c.text(.email) ?? ""
        role = c.text(.role) ?? "user"
        language = c.maybe(.language) ?? .en
        timeZoneID = c.text(.timeZoneID) ?? TimeZone.current.identifier
        sex = c.maybe(.sex)
        birthYear = c.int(.birthYear)
        heightCm = c.number(.heightCm)
        activity = c.number(.activity)
        goalWeightKg = c.number(.goalWeightKg)
        googleLinked = c.flag(.googleLinked) ?? false
        appleLinked = c.flag(.appleLinked) ?? false
        createdAt = c.moment(.createdAt)
        adultConfirmedAt = c.moment(.adultConfirmedAt)
        termsAcceptedAt = c.moment(.termsAcceptedAt)
        termsVersion = c.text(.termsVersion)
        healthConsentAt = c.moment(.healthConsentAt)
        healthConsentRevokedAt = c.moment(.healthConsentRevokedAt)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(email, forKey: .email)
        try c.encode(role, forKey: .role)
        try c.encode(language, forKey: .language)
        try c.encode(timeZoneID, forKey: .timeZoneID)
        try c.encodeIfPresent(sex, forKey: .sex)
        try c.encodeIfPresent(birthYear, forKey: .birthYear)
        try c.encodeIfPresent(heightCm, forKey: .heightCm)
        try c.encodeIfPresent(activity, forKey: .activity)
        try c.encodeIfPresent(goalWeightKg, forKey: .goalWeightKg)
        try c.encode(googleLinked, forKey: .googleLinked)
        try c.encode(appleLinked, forKey: .appleLinked)
        try c.encodeMoment(createdAt, .createdAt)
        try c.encodeMoment(adultConfirmedAt, .adultConfirmedAt)
        try c.encodeMoment(termsAcceptedAt, .termsAcceptedAt)
        try c.encodeIfPresent(termsVersion, forKey: .termsVersion)
        try c.encodeMoment(healthConsentAt, .healthConsentAt)
        try c.encodeMoment(healthConsentRevokedAt, .healthConsentRevokedAt)
    }
}

/// GET /me: the person and what is open to them.
public struct Me: Codable, Hashable, Sendable {
    public enum ConsentReason: Sendable, Hashable { case firstTime, textsChanged, revoked }

    public var user: UserProfile
    /// The server's own AI (photo of a plate, of a label, a phrase) works for this account.
    public var aiEnabled: Bool
    /// false: the account was made through Google or Apple and has no password yet.
    public var hasPassword: Bool
    /// The diary is closed until the three consents are given. Export and deletion work.
    public var consentRequired: Bool

    public init(user: UserProfile, aiEnabled: Bool = false, hasPassword: Bool = true, consentRequired: Bool = false) {
        self.user = user; self.aiEnabled = aiEnabled; self.hasPassword = hasPassword; self.consentRequired = consentRequired
    }
    /// Why the consent screen is shown; nil when it is not needed.
    public var consentReason: ConsentReason? {
        guard consentRequired else { return nil }
        return user.healthConsentRevokedAt != nil ? .revoked : user.termsAcceptedAt != nil ? .textsChanged : .firstTime
    }

    enum CodingKeys: String, CodingKey {
        case user, aiEnabled = "ai_enabled", hasPassword = "has_password", consentRequired = "consent_required"
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = try c.decode(UserProfile.self, forKey: .user)
        aiEnabled = c.flag(.aiEnabled) ?? false
        hasPassword = c.flag(.hasPassword) ?? true
        // Missing means an unreadable answer: ask rather than assume consent.
        consentRequired = c.flag(.consentRequired) ?? true
    }
}

/// The three marks of the consent screen. The server takes them only together.
public struct ConsentMarks: Hashable, Sendable {
    public var adult: Bool
    public var terms: Bool
    public var health: Bool
    public init(adult: Bool = false, terms: Bool = false, health: Bool = false) { self.adult = adult; self.terms = terms; self.health = health }
    public var isComplete: Bool { adult && terms && health }
}

/// An edit of the profile: only the fields set here are sent.
public struct ProfileChange: Hashable, Sendable {
    public var language: AppLanguage?
    public var timeZoneID: String?
    public var sex: FieldChange<Sex>
    public var birthYear: FieldChange<Int>
    public var heightCm: FieldChange<Double>
    public var activity: FieldChange<Double>
    public var goalWeightKg: FieldChange<Double>

    public init(language: AppLanguage? = nil, timeZoneID: String? = nil, sex: FieldChange<Sex> = .keep, birthYear: FieldChange<Int> = .keep,
                heightCm: FieldChange<Double> = .keep, activity: FieldChange<Double> = .keep, goalWeightKg: FieldChange<Double> = .keep) {
        self.language = language; self.timeZoneID = timeZoneID; self.sex = sex; self.birthYear = birthYear; self.heightCm = heightCm
        self.activity = activity; self.goalWeightKg = goalWeightKg
    }
    var body: JSONValue {
        var o: [String: JSONValue] = [:]
        if let v = language { o["locale"] = .string(v.rawValue) }
        if let v = timeZoneID { o["timezone"] = .string(v) }
        sex.put("sex", into: &o) { .string($0.rawValue) }
        birthYear.put("birth_year", into: &o) { .number(Double($0)) }
        heightCm.put("height_cm", into: &o) { .number($0) }
        activity.put("activity", into: &o) { .number($0) }
        goalWeightKg.put("goal_weight_kg", into: &o) { .number($0) }
        return .object(o)
    }
}

/// What the goal calculator needs. A suggestion only: the person saves the targets themselves.
public struct GoalCalculation: Hashable, Sendable {
    public var sex: Sex
    public var birthYear: Int
    public var heightCm: Double
    public var weightKg: Double
    /// 1.2 (sitting) ... 1.9.
    public var activity: Double
    /// Weekly weight change in % of body weight; negative to lose. The web app offers -0.5, 0 and 0.25.
    public var weeklyRatePercent: Double

    public init(sex: Sex, birthYear: Int, heightCm: Double, weightKg: Double, activity: Double = 1.4, weeklyRatePercent: Double = 0) {
        self.sex = sex; self.birthYear = birthYear; self.heightCm = heightCm; self.weightKg = weightKg
        self.activity = activity; self.weeklyRatePercent = weeklyRatePercent
    }
    /// nil while the profile or the weight is not filled in.
    public init?(profile: UserProfile, weightKg: Double?, weeklyRatePercent: Double) {
        guard let sex = profile.sex, let year = profile.birthYear, let height = profile.heightCm, let weightKg else { return nil }
        self.init(sex: sex, birthYear: year, heightCm: height, weightKg: weightKg, activity: profile.activity ?? 1.4, weeklyRatePercent: weeklyRatePercent)
    }
    var body: JSONValue {
        .object(["sex": .string(sex.rawValue), "birth_year": .number(Double(birthYear)), "height_cm": .number(heightCm),
                 "weight_kg": .number(weightKg), "activity": .number(activity), "rate_pct": .number(weeklyRatePercent)])
    }
}

public struct GoalSuggestion: Codable, Hashable, Sendable {
    /// Energy at rest and with everyday activity, kcal a day.
    public var bmr: Double
    public var tdee: Double
    public var goals: Goals
    /// English texts of the server; the app shows its own from `isAggressive` and `goals.isVeryLow`.
    public var warnings: [String]
    /// The person counts activity, so the server has taken the level of a sedentary person (1.2) whatever was asked.
    public var activityCounted = false
    enum CodingKeys: String, CodingKey { case bmr, tdee, goals, warnings, activityCounted = "activity_counted" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goals = try c.decode(Goals.self, forKey: .goals)
        bmr = c.number(.bmr) ?? 0
        tdee = c.number(.tdee) ?? 0
        warnings = c.list(.warnings)
        activityCounted = c.flag(.activityCounted) ?? false
    }
}

/// The answer to saved targets.
public struct SavedGoals: Codable, Hashable, Sendable {
    public var goals: Goals?
    public var warnings: [String]
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goals = c.maybe(.goals)
        warnings = c.list(.warnings)
    }
}

/// The answer to switching "Count activity": the saved targets from today on and how the calorie target moved. nil: it did not move.
public struct ActivityModeAnswer: Decodable, Hashable, Sendable {
    public var goals: Goals?
    public var targetChange: (from: Double, to: Double)? { change.map { ($0.from, $0.to) } }
    private var change: Change?
    private struct Change: Decodable, Hashable, Sendable { var from: Double; var to: Double }
    enum CodingKeys: String, CodingKey { case goals, change = "target_change" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goals = c.maybe(.goals)
        change = c.maybe(.change)
    }
}

// ----- AI connections -----

/// An AI app or a personal key with access to the diary.
public struct AIConnection: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// "oauth" (an AI app) or "pat" (a personal key).
    public var kind: String
    public var name: String
    /// Space separated: "food:read food:write".
    public var scopes: String
    public var createdAt: Date?
    public var lastUsedAt: Date?

    public var isPersonalKey: Bool { kind == "pat" }
    public var canWrite: Bool { scopes.split(separator: " ").contains("food:write") }

    enum CodingKeys: String, CodingKey { case id, kind, name, scopes, createdAt = "created_at", lastUsedAt = "last_used_at" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        kind = c.text(.kind) ?? ""
        name = c.text(.name) ?? ""
        scopes = c.text(.scopes) ?? ""
        createdAt = c.moment(.createdAt)
        lastUsedAt = c.moment(.lastUsedAt)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(name, forKey: .name)
        try c.encode(scopes, forKey: .scopes)
        try c.encodeMoment(createdAt, .createdAt)
        try c.encodeMoment(lastUsedAt, .lastUsedAt)
    }
}

/// A new personal key. The key itself is shown once and never stored by the app.
public struct NewAIKey: Decodable, Hashable, Sendable {
    public var id: String
    public var key: String
}

/// One line of the log of what was done to the diary and by whom.
public struct AuditAction: Decodable, Hashable, Sendable, Identifiable {
    public var id: String
    public var action: String
    public var at: Date?
    /// The AI connection; nil: the app itself.
    public var connection: String?

    enum CodingKeys: String, CodingKey { case id, action, at, connection }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.requiredText(.id)
        action = c.text(.action) ?? ""
        at = c.moment(.at)
        connection = c.text(.connection)
    }
}

/// A one-time link from an invitation or a password reset (https://.../welcome?token=...).
public struct LinkInfo: Decodable, Hashable, Sendable {
    public var email: String
    /// "invite" or "reset".
    public var kind: String
    public var isInvitation: Bool { kind == "invite" }
}
