import Foundation

struct PhraseWord: Hashable {
    /// As typed, for the name.
    var raw: String
    /// Folded, for comparing.
    var key: String
    init(_ raw: String) { self.raw = raw; key = TextNormalizer.fold(raw) }
}

enum PhraseToken: Hashable {
    case word(PhraseWord)
    case number(Double, isApproximate: Bool)
    /// A comma, a full stop, a new line: nothing goes over it.
    case stop
}

/// Cuts a phrase into words, numbers and stops. Knows how numbers are written: "0,5", "1/2", "1½", "2-3", "1 000", "200г", "5 %", "8:30".
struct PhraseLexer {
    private let c: [Character]
    private let language: AppLanguage
    private var i = 0
    private var out: [PhraseToken] = []

    static func tokens(_ text: String, _ language: AppLanguage) -> [PhraseToken] {
        var l = PhraseLexer(text, language)
        while l.i < l.c.count { l.step() }
        return l.out
    }
    private init(_ text: String, _ language: AppLanguage) {
        c = Array(text.prefix(PhraseParser.maxLength).precomposedStringWithCanonicalMapping)
        self.language = language
    }

    private func at(_ k: Int) -> Character? { k >= 0 && k < c.count ? c[k] : nil }
    private func isDigit(_ k: Int) -> Bool { at(k).map { $0.isASCII && $0.isNumber } ?? false }
    private func isLetter(_ k: Int) -> Bool { at(k)?.isLetter ?? false }
    private func isSpace(_ k: Int) -> Bool { at(k).map { $0.isWhitespace && !$0.isNewline } ?? false }
    private func skipSpaces(_ k: Int) -> Int { var k = k; while isSpace(k) { k += 1 }; return k }
    private func digits(_ k: Int) -> String { k < c.count ? String(c[k...].prefix { $0.isASCII && $0.isNumber }) : "" }
    private func letters(_ k: Int) -> String { k < c.count ? String(c[k...].prefix { $0.isLetter }) : "" }
    private var lastWord: String? { if case .word(let w)? = out.last { w.key } else { nil } }

    private mutating func stop() { if let l = out.last, l != .stop { out.append(.stop) } }
    private mutating func add(_ word: String) { out.append(.word(PhraseWord(word))) }

    private mutating func step() {
        let ch = c[i]
        if isDigit(i) { return number() }
        if ch.isLetter { return word() }
        if let f = Self.fractions[ch] { i += 1; return append(fraction: f) }
        switch ch {
        case _ where ch.isNewline: stop()
        case ",", ";", "•", "+", "|", "!", "?", "…": stop()
        case ".":
            // "ч. л.", "200 г. творога" go on.
            if !(lastWord.map { PhraseLexicon.abbreviations.contains($0) } ?? false) { stop() }
        case "/": if isLetter(i - 1), isLetter(i + 1) { stop() }
        case "~", "≈": add("~")
        case "&": add("&")
        case "*", "×": add("×")
        default: break // brackets, quotes, dashes, colons, emoji
        }
        i += 1
    }

    // MARK: Numbers

    private static let fractions: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 0.3333, "⅔": 0.6667]

    /// "1 1/2", "1½": added to the whole number before it.
    private mutating func append(fraction f: Double) {
        if case .number(let v, let a)? = out.last, v >= 1, v == v.rounded(), v < 20 { out[out.count - 1] = .number(v + f, isApproximate: a) }
        else { out.append(.number(f, isApproximate: false)) }
    }

    private mutating func number() {
        let start = i
        var d = digits(i)
        i += d.count
        // "8:30"
        if at(i) == ":", digits(i + 1).count == 2 { i += 3; return dropPreposition() }
        // "1. Творог" in a list
        if d.count <= 2, at(i) == "." || at(i) == ")", isSpace(i + 1), isLetter(skipSpaces(i + 1)), isFirstInLine(start) { i += 1; return stop() }
        if d != "0", d.count <= 3, isSpace(i), isThousands(i + 1, first: d) { d += digits(i + 1); i += 4 }

        var value = Double(d) ?? 0, raw = d
        if at(i) == "." || at(i) == ",", isDigit(i + 1) {
            let f = digits(i + 1), next = i + 1 + f.count
            if at(next) == ".", isDigit(next + 1) { i = next + 1 + digits(next + 1).count; return dropPreposition() } // a date
            let isGrouped = at(i) == "," && language == .en && f.count == 3 && d.count <= 3 && d != "0"
            value = Double(isGrouped ? d + f : d + "." + f) ?? value
            raw = d + "." + f
            i = next
        } else if at(i) == "/", let b = Double(digits(i + 1)), b > 1, b <= 10, value < b {
            i += 1 + digits(i + 1).count
            return append(fraction: value / b)
        } else if let f = at(i).flatMap({ Self.fractions[$0] }) {
            value += f
            i += 1
        }
        // "2-3", "200 – 250"
        var isApproximate = false
        let dash = skipSpaces(i), second = skipSpaces(dash + 1)
        if let h = at(dash), "-–—".contains(h), isDigit(second) {
            let text = String(c[second...].prefix { ($0.isASCII && $0.isNumber) || $0 == "." || $0 == "," }).trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
            if let b = NumberText.parse(text), b > value, b <= 3 * value { value = (value + b) / 2; isApproximate = true; i = second + text.count }
        }

        let after = skipSpaces(i), next = letters(after), key = TextNormalizer.fold(next)
        // "5 %", "5 процентов": a part of the name.
        if at(after) == "%" { i = after + 1; return add(raw + "%") }
        if ["процент", "procent", "percent"].contains(where: key.hasPrefix) || key == "proc" { i = after + next.count; return add(raw + "%") }
        // "7pm", "8 часов утра"
        if value <= 24, PhraseLexicon.timeWords.contains(key) {
            i = after + next.count
            while case let w = letters(skipSpaces(i)), PhraseLexicon.timeWords.contains(TextNormalizer.fold(w)) { i = skipSpaces(i) + w.count }
            if at(i) == "." { i += 1 }
            return dropPreposition()
        }
        // "кофе 3 в 1", "kava 3 viename"
        if d == "3", key == "viename" { i = after + next.count; return add("3 " + next) }
        if d == "3", key == "в" || key == "in", case let k = skipSpaces(after + next.count), digits(k) == "1" { i = k + 1; return add("3" + next + "1") }
        if after == i, !next.isEmpty {
            // "200г", "2x60" are an amount, "7up" is a name.
            let isAmount = key == "x" || key == "х" || PhraseLexicon.unit(key) != nil || ["ч", "a", "v", "arb", "valg"].contains(key)
                || PhraseLexicon.calories.contains(key)
            if !isAmount {
                let rest = String(c[i...].prefix { $0.isLetter || $0.isNumber })
                i += rest.count
                return add(raw + rest)
            }
        } else if at(i) == "-", ["х", "и", "ти", "ми", "мя", "я", "е"].contains(TextNormalizer.fold(letters(i + 1))) {
            i += 1 + letters(i + 1).count // "2-х яиц"
        }
        out.append(.number(value, isApproximate: isApproximate))
    }

    private func isFirstInLine(_ k: Int) -> Bool {
        var k = k - 1
        while k >= 0, !c[k].isNewline { if !c[k].isWhitespace, !"-–—•*".contains(c[k]) { return false }; k -= 1 }
        return true
    }
    /// "1 000", "1 500 мл": a group of three digits. "2 200 г" stays two numbers: "яйца 2 200 г творога".
    private func isThousands(_ k: Int, first: String) -> Bool {
        let d = digits(k)
        guard d.count == 3 else { return false }
        return d.hasPrefix("0") || (first == "1" && ["г", "гр", "грамм", "мл", "g", "gr", "ml"].contains(TextNormalizer.fold(letters(skipSpaces(k + 3)))))
    }
    /// "в 8:30", "at 8 am": the preposition goes with the time.
    private mutating func dropPreposition() {
        while let w = lastWord, ["в", "к", "около", "at", "apie", "around", "~"].contains(w) { out.removeLast() }
    }

    // MARK: Words

    private mutating func word() {
        let start = i
        // "кока-кола", "M&M", "o'brien": one word
        while let ch = at(i), ch.isLetter || ch.isNumber || ("-'’&".contains(ch) && isLetter(i + 1)) { i += 1 }
        let raw = String(c[start..<i])
        let w = PhraseWord(raw)
        if w.key == "w", at(i) == "/" { i += 1; return add("with") }
        let p = raw.split(separator: "-").map { PhraseWord(String($0)) }
        if p.count == 2 {
            if let a = PhraseLexicon.numbers[p[0].key], let b = PhraseLexicon.numbers[p[1].key] {
                // "twenty-five", "два-три"
                let isSum = a >= 20 && b < 10
                return out.append(.number(isSum ? a + b : (a + b) / 2, isApproximate: !isSum))
            }
            // "half-cup", "пол-литра"
            if PhraseLexicon.fractions[p[0].key] != nil || PhraseLexicon.numbers[p[0].key] != nil { return out += p.map(PhraseToken.word) }
        }
        out += Self.half(w) ?? [.word(w)]
    }
    /// "полстакана", "полбанана", "puslitris": half of a unit or of something that is counted.
    private static func half(_ w: PhraseWord) -> [PhraseToken]? {
        if PhraseLexicon.oneAndHalf.contains(w.key) || PhraseLexicon.fractions[w.key] != nil || PhraseLexicon.meals[w.key] != nil { return nil }
        if w.key.hasPrefix("puslitr") { return [.number(0.5, isApproximate: false), .word(PhraseWord("litras"))] }
        if w.key.hasPrefix("puskil") { return [.number(0.5, isApproximate: false), .word(PhraseWord("kg"))] }
        guard w.raw.count == w.key.count, w.raw.count >= 6, w.key.hasPrefix("пол") || w.key.hasPrefix("pus") else { return nil }
        let rest = PhraseWord(String(w.raw.dropFirst(3)))
        guard PhraseLexicon.unit(rest.key) != nil || (rest.key.count >= 4 && TypicalWeights.hasPiece(rest.key)) else { return nil }
        return [.number(0.5, isApproximate: false), .word(rest)]
    }
}
