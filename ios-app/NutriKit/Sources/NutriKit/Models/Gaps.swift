import Foundation

/// GET /gaps: what "What fills the gaps" is counted from. Today with its vitamins; the lunches, dinners and snacks of the last four weeks, each
/// entry with its vitamins for the amount eaten; the own recipes of which a portion fits into what is left of the day. Nothing in it is made up:
/// the phone only picks and adds.
public struct GapsSources: Decodable, Hashable, Sendable {
    public struct PastDay: Decodable, Hashable, Sendable {
        public let date: DiaryDate
        public let entries: [DiaryEntry]

        public init(date: DiaryDate, entries: [DiaryEntry]) { self.date = date; self.entries = entries }
        enum CodingKeys: String, CodingKey { case date, entries }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = try c.decode(DiaryDate.self, forKey: .date)
            entries = c.list(.entries)
        }
    }
    public let day: DiaryDay
    public let past: [PastDay]
    public let recipes: [Recipe]

    public init(day: DiaryDay, past: [PastDay], recipes: [Recipe]) { self.day = day; self.past = past; self.recipes = recipes }
    enum CodingKeys: String, CodingKey { case day, past, recipes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(DiaryDay.self, forKey: .day)
        past = c.list(.past)
        recipes = c.list(.recipes)
    }
}
