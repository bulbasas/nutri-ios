import Foundation

/// ISO 8601 moments as the server writes them ("2026-12-10T07:15:30.123Z"). Own code: the Foundation formatters differ between platforms.
enum Timestamp {
    static func parse(_ text: String) -> Date? {
        let s = Array(text.trimmingCharacters(in: .whitespaces))
        guard s.count >= 16, s[10] == "T" || s[10] == " ", let day = DiaryDate(String(s[0..<10])) else { return nil }
        func two(_ i: Int) -> Int? { i + 1 < s.count ? Int(String(s[i...(i + 1)])) : nil }
        guard let h = two(11), s[13] == ":", let m = two(14), h < 25, m < 60 else { return nil }
        var i = 16, seconds = 0.0
        if i < s.count, s[i] == ":" {
            guard let sec = two(i + 1), sec < 61 else { return nil }
            seconds = Double(sec); i += 3
            if i < s.count, s[i] == "." || s[i] == "," {
                var frac = "0."; i += 1
                while i < s.count, s[i].isASCII, s[i].isNumber { frac.append(s[i]); i += 1 }
                seconds += Double(frac) ?? 0
            }
        }
        var offset = 0
        let zone = String(s[i...])
        if !(zone == "Z" || zone == "z") {
            guard let sign = zone.first, sign == "+" || sign == "-" else { return nil }
            let d = zone.dropFirst().filter(\.isNumber)
            guard d.count == 2 || d.count == 4, let zh = Int(d.prefix(2)) else { return nil }
            offset = (zh * 3600 + (Int(d.dropFirst(2)) ?? 0) * 60) * (sign == "-" ? -1 : 1)
        }
        return Date(timeIntervalSince1970: Double(day.dayNumber * 86_400 + h * 3600 + m * 60 - offset) + seconds)
    }

    static func string(_ date: Date) -> String {
        let ms = Int((date.timeIntervalSince1970 * 1000).rounded())
        let dayMs = 86_400_000
        let day = Int((Double(ms) / Double(dayMs)).rounded(.down))
        let rest = ms - day * dayMs
        func pad(_ v: Int, _ n: Int) -> String { let t = String(v); return String(repeating: "0", count: max(0, n - t.count)) + t }
        return "\(DiaryDate(dayNumber: day))T\(pad(rest / 3_600_000, 2)):\(pad(rest / 60_000 % 60, 2)):\(pad(rest / 1000 % 60, 2)).\(pad(rest % 1000, 3))Z"
    }
}
