import Foundation

/// A calendar day of the diary ("2026-12-10"): no time and no time zone, so it never shifts when the phone travels or the clock changes.
/// Turn a moment into a day, or a day into a moment, only with an explicit time zone.
public struct DiaryDate: Hashable, Comparable, Sendable, LosslessStringConvertible {
    /// Days since 1970-01-01.
    public let dayNumber: Int

    public init(dayNumber: Int) { self.dayNumber = dayNumber }

    /// Strictly "YYYY-MM-DD" and a day that exists: "2026-02-30" is nil.
    public init?(_ description: String) {
        let c = Array(description.utf8)
        guard c.count == 10, c[4] == 45, c[7] == 45 else { return nil }
        func digits(_ r: Range<Int>) -> Int? {
            var v = 0
            for i in r { guard c[i] >= 48, c[i] <= 57 else { return nil }; v = v * 10 + Int(c[i] - 48) }
            return v
        }
        guard let y = digits(0..<4), let m = digits(5..<7), let d = digits(8..<10) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        let n = Self.number(year, month, day)
        let back = Self.civil(n)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        dayNumber = n
    }

    /// The day on the wall calendar of `timeZone` at this moment.
    public init(_ moment: Date, in timeZone: TimeZone) {
        let local = moment.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: moment))
        dayNumber = Int((local / 86_400).rounded(.down))
    }

    public var year: Int { Self.civil(dayNumber).year }
    public var month: Int { Self.civil(dayNumber).month }
    public var day: Int { Self.civil(dayNumber).day }
    /// 1 = Monday ... 7 = Sunday.
    public var isoWeekday: Int { let r = (dayNumber + 3) % 7; return (r < 0 ? r + 7 : r) + 1 }
    public var startOfWeek: DiaryDate { adding(days: 1 - isoWeekday) }

    public func adding(days: Int) -> DiaryDate { DiaryDate(dayNumber: dayNumber + days) }
    public func days(since other: DiaryDate) -> Int { dayNumber - other.dayNumber }

    /// The first moment of the day (00:00, or later where the clock jumps over midnight).
    public func start(in timeZone: TimeZone) -> Date {
        var t = moment(hour: 0, minute: 0, in: timeZone)
        // Where midnight does not exist, the plain arithmetic lands just before the jump, still on the previous day.
        if DiaryDate(t, in: timeZone) < self, let jump = timeZone.nextDaylightSavingTimeTransition(after: t) { t = jump }
        return t
    }

    /// The moment the clock of `timeZone` shows this time on this day.
    public func moment(hour: Int, minute: Int = 0, in timeZone: TimeZone) -> Date {
        let wall = Double(dayNumber) * 86_400 + Double(hour * 3600 + minute * 60)
        var t = Date(timeIntervalSince1970: wall)
        for _ in 0..<2 { t = Date(timeIntervalSince1970: wall - Double(timeZone.secondsFromGMT(for: t))) }
        return t
    }

    public var description: String {
        let c = Self.civil(dayNumber)
        func pad(_ v: Int, _ n: Int) -> String { let s = String(v); return String(repeating: "0", count: max(0, n - s.count)) + s }
        return "\(pad(c.year, 4))-\(pad(c.month, 2))-\(pad(c.day, 2))"
    }

    public static func < (a: DiaryDate, b: DiaryDate) -> Bool { a.dayNumber < b.dayNumber }

    // Days <-> civil dates of the proleptic Gregorian calendar (H. Hinnant's algorithms).
    static func number(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        return era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
    }
    static func civil(_ number: Int) -> (year: Int, month: Int, day: Int) {
        let z = number + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let month = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (month <= 2 ? 1 : 0), month, doy - (153 * mp + 2) / 5 + 1)
    }
}

extension DiaryDate: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let d = DiaryDate(s) else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "not a YYYY-MM-DD day") }
        self = d
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

/// "Now" as the diary sees it: the profile's time zone decides which day it is and which meal is on, as on the server.
public struct DiaryClock: Sendable {
    public var timeZone: TimeZone
    public var now: @Sendable () -> Date

    public init(timeZone: TimeZone, now: @escaping @Sendable () -> Date = { Date() }) {
        self.timeZone = timeZone
        self.now = now
    }
    /// An unknown identifier (a newer tz database on the server) falls back to the zone of the phone.
    public init(timeZoneID: String, now: @escaping @Sendable () -> Date = { Date() }) {
        self.init(timeZone: TimeZone(identifier: timeZoneID) ?? .current, now: now)
    }

    public var today: DiaryDate { DiaryDate(now(), in: timeZone) }
    /// 0...23.
    public var hour: Int { Self.hour(now(), in: timeZone) }
    public var currentMeal: Meal { Meal.forHour(hour) }
    /// When today ends: the moment widgets and the open diary have to switch to a new day.
    public var nextMidnight: Date { today.adding(days: 1).start(in: timeZone) }

    static func hour(_ moment: Date, in timeZone: TimeZone) -> Int {
        let local = Int((moment.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: moment))).rounded(.down))
        let s = ((local % 86_400) + 86_400) % 86_400
        return s / 3600
    }
}
