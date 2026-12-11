import Foundation

/// The text of a label cut into words and numbers, each with its place on the photo.
struct LabelToken {
    enum Unit { case g, mg, ml, kcal, kJ, percent, other }
    enum Kind {
        /// Folded: no diacritics, lower case.
        case word(String)
        case number(Number)
        /// A full stop or a semicolon: the number behind it belongs to something else.
        case stop
    }
    struct Number {
        var value: Double
        var unit: Unit?
        /// "<0,5"
        var isBound = false
        /// "3,2-3,8", "1.23.4", a line the camera hardly saw.
        var isUnclear = false
        /// One space after another number: "1 234".
        var isGlued = false
        var text = ""
    }
    var kind: Kind
    /// The middle, and the ends, in parts of the picture.
    var x: Double, left: Double, right: Double

    var word: String? { if case .word(let w) = kind { w } else { nil } }
    var number: Number? { if case .number(let n) = kind { n } else { nil } }
}

enum LabelText {
    private static let units: [String: LabelToken.Unit] = {
        var d: [String: LabelToken.Unit] = [:]
        for (u, words) in [(LabelToken.Unit.g, "g gr г гр q r gram grams"), (.mg, "mg мг rng"), (.ml, "ml мл mi"), (.kcal, "kcal kcai keal kca1 kcat kkal ккал ккап kcals"),
                           (.kJ, "kj kд кдж кдх kjoule kjoules кджоуль")] { for w in words.split(separator: " ") { d[String(w)] = u } }
        return d
    }()
    static func unit(_ word: String) -> LabelToken.Unit? { units[word] }

    static func tokens(_ line: OCRLine) -> [LabelToken] {
        var c = Array(line.text)
        fixDigits(&c)
        let count = Double(max(1, c.count))
        func at(_ i: Int) -> Double { line.box.minX + line.box.width * Double(i) / count }
        var out: [LabelToken] = []
        func add(_ kind: LabelToken.Kind, _ from: Int, _ to: Int) { out.append(LabelToken(kind: kind, x: (at(from) + at(to)) / 2, left: at(from), right: at(to))) }
        var i = 0, isBound = false
        while i < c.count {
            let ch = c[i]
            if isDigit(ch) {
                let start = i
                var j = i, text = ""
                while j < c.count {
                    if isDigit(c[j]) { text.append(c[j]); j += 1; continue }
                    // "0,5", and "0, 5" as the camera likes to see it.
                    if c[j] == "," || c[j] == ".", j + 1 < c.count {
                        if isDigit(c[j + 1]) { text.append(c[j]); j += 1; continue }
                        if c[j + 1] == " ", j + 2 < c.count, isDigit(c[j + 2]), text == "0", out.last?.number == nil || c[j] == "," { text.append(c[j]); j += 2; continue }
                    }
                    break
                }
                var n = LabelToken.Number(value: 0, isBound: isBound, isUnclear: line.confidence < 0.25, text: text)
                isBound = false
                if case .number(let before)? = out.last?.kind, before.unit == nil, start >= 2, c[start - 1] == " ", isDigit(c[start - 2]) { n.isGlued = true }
                // The unit: at once or after a space.
                var k = j
                while k < c.count, c[k] == " " || c[k] == "\u{A0}" { k += 1 }
                var isCode = false
                if k < c.count, c[k] == "%" { n.unit = .percent; j = k + 1 }
                else if k < c.count, c[k].isLetter || c[k] == "°" {
                    var e = k
                    while e < c.count, c[e].isLetter || c[e] == "°" || (c[e] == "1" && e > k) { e += 1 }
                    let w = TextNormalizer.fold(String(c[k..<e]))
                    if let u = units[w] { n.unit = u; j = e }
                    else if ["kg", "кг", "cm", "см", "mm", "мм", "l", "л", "µg", "μg", "mkg", "мкг", "ug", "°c", "°", "c"].contains(w) { n.unit = .other; j = e }
                    else if k == j { isCode = true; j = e } // "7up", "3x"
                }
                // "3,2-3,8 g": two numbers for one thing.
                var r = j
                while r < c.count, c[r] == " " { r += 1 }
                if n.unit != .percent, r + 1 < c.count, "-–—".contains(c[r]), isDigit(c[r + 1]), r == j, n.unit == nil {
                    var e = r + 1
                    while e < c.count, isDigit(c[e]) || ((c[e] == "," || c[e] == ".") && e + 1 < c.count && isDigit(c[e + 1])) { e += 1 }
                    n.isUnclear = true
                    var u = e
                    while u < c.count, c[u] == " " { u += 1 }
                    var v = u
                    while v < c.count, c[v].isLetter { v += 1 }
                    if v > u, let unit = units[TextNormalizer.fold(String(c[u..<v]))] { n.unit = unit; e = v }
                    j = e
                }
                let parsed = value(text, n.unit)
                n.value = parsed ?? 0
                n.isUnclear = n.isUnclear || parsed == nil
                if !isCode { add(.number(n), start, j) }
                i = j
            } else if ch.isLetter {
                var e = i
                while e < c.count, c[e].isLetter || isDigit(c[e]) { e += 1 }
                // "vitamin B12": a word with digits in it is a word.
                add(.word(TextNormalizer.fold(String(c[i..<e]))), i, e)
                i = e
            } else {
                switch ch {
                case "<", "≤", "‹", "˂", "＜": isBound = true
                case "%": add(.word("%"), i, i + 1)
                case ";": add(.stop, i, i + 1)
                case ".":
                    // "m.", "ne maž." are no ends: a full stop stands before a space and a capital.
                    if i + 2 < c.count, c[i + 1] == " ", c[i + 2].isUppercase, i > 1, c[i - 1].isLetter, c[i - 2].isLetter { add(.stop, i, i + 1) }
                default: break
                }
                i += 1
            }
        }
        return bounds(out)
    }
    private static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }

    /// "O,5" and "l,5" are numbers.
    private static func fixDigits(_ c: inout [Character]) {
        func isPoint(_ i: Int) -> Bool { c.indices.contains(i) && (c[i] == "," || c[i] == ".") }
        func digit(_ i: Int) -> Bool { c.indices.contains(i) && isDigit(c[i]) }
        func letter(_ i: Int) -> Bool { c.indices.contains(i) && c[i].isLetter }
        let zeros: Set<Character> = ["O", "o", "О", "о", "Q"], ones: Set<Character> = ["l", "I", "|"]
        for i in c.indices {
            if isPoint(i + 1), digit(i + 2), !letter(i - 1), !digit(i - 1) {
                if zeros.contains(c[i]) { c[i] = "0" } else if ones.contains(c[i]) { c[i] = "1" }
            }
            // "1O g", "0,O5"
            if zeros.contains(c[i]), digit(i - 1) || (isPoint(i - 1) && digit(i - 2)), !letter(i + 1) { c[i] = "0" }
        }
    }

    /// "1.234 kJ" is a thousand and more, "1.234 g" is one and a bit.
    private static func value(_ text: String, _ unit: LabelToken.Unit?) -> Double? {
        if unit == .kJ || unit == .kcal, let cut = text.lastIndex(where: { $0 == "," || $0 == "." }), text.distance(from: cut, to: text.endIndex) == 4,
           text.filter({ $0 == "," || $0 == "." }).count == 1 {
            return Double(text.filter(\.isNumber))
        }
        return NumberText.parse(text)
    }

    private static let less: Set<String> = ["less", "maziau", "менее", "меньше", "weniger", "mniej", "below", "under", "mazak", "alla"]
    /// "less than 0,5 g", "mažiau kaip 0,5 g", "менее 0,5 г".
    private static func bounds(_ t: [LabelToken]) -> [LabelToken] {
        var t = t
        for i in t.indices where t[i].word.map(less.contains) ?? false {
            for k in (i + 1)..<max(i + 1, min(i + 3, t.count)) { if var n = t[k].number { n.isBound = true; t[k].kind = .number(n); break } }
        }
        return t
    }
}

/// The words of labels: Lithuanian, Russian, English, German, Polish, with Latvian and Estonian, which stand on the same packs. Folded.
enum LabelWords {
    enum Kind: Hashable {
        case nutrient(Nutrient), sodium, energy
        /// "Total carbohydrate" of American labels counts the fiber in.
        case totalCarbs
        /// A nutrient the diary does not keep: its number belongs to nobody. Also what turns "fat" into "trans fat".
        case other
    }
    private static let exact: [String: Kind] = {
        var d: [String: Kind] = [:]
        func put(_ words: String, _ k: Kind) { for w in words.split(separator: " ") { d[String(w)] = k } }
        put("fat fats fett fette jir rasv ", .nutrient(.fat))
        put("salt salz sol sals sool соль соли", .nutrient(.salt))
        put("carbs carb", .nutrient(.carbs))
        put("sod sodu", .sodium)
        put("calories calorie kalorijos kalorije калории", .energy)
        put("mono poly trans epa dha ala mufa pufa", .other)
        return d
    }()
    /// The longest beginning that fits wins.
    private static let beginnings: [(String, Kind)] = {
        func rows(_ words: String, _ k: Kind) -> [(String, Kind)] { words.split(separator: " ").map { (String($0), k) } }
        var d: [(String, Kind)] = []
        d += rows("energ энерг калорийн brennwert kaloring kalorijn kalorycz", .energy)
        d += rows("baltym белк белок protein eiweis eiweiss bialk olbaltum valgu valk", .nutrient(.protein))
        d += rows("riebal жир fetts tluszcz tauk rasva", .nutrient(.fat))
        d += rows("soci насыщ saturat gesatt nasycon piesatinat kullastun", .nutrient(.saturatedFat))
        d += rows("angliavand углевод carbohydr kohlenhydr weglowodan oglhidrat oglhidr susivesik", .nutrient(.carbs))
        d += rows("cukr cukur сахар sugar zucker suhkr", .nutrient(.sugars))
        d += rows("skaidul клетчатк волокн fibre fiber ballast blonnik skiedrv kiudain", .nutrient(.fiber))
        d += rows("drusk", .nutrient(.salt))
        d += rows("natri натри sodium naatrium", .sodium)
        d += rows("""
        nesoci mononesoci polinesoci mononenas polinen мононен полинен ненасыщ unsatur monounsat polyunsat ungesatt jednonien wielonien nienasyc nepiesat
        monoun polyun mononien transr транс transf omega омега cholest холест
        krakmol крахмал starch starke skrobi polioli полиол polyol poliol mehrwert alkohol алкогол alcohol laktoz лактоз lactos
        vitamin витамин kalci кальци calci wapn gelez желез iron eisen kalis kali калии potass magni магни fosfor фосфор cink цинк jod иод kofein кофеин caffein taurin
        prideti dodan добавлен added zugesetzt
        """.split(whereSeparator: \.isWhitespace).joined(separator: " "), .other)
        return d.sorted { $0.0.count > $1.0.count }
    }()

    static func kind(_ w: String) -> Kind? {
        if let k = exact[w] { return k }
        guard w.count >= 3 else { return nil }
        if let hit = beginnings.first(where: { w.hasPrefix($0.0) }) { return hit.1 }
        // One letter misread: "Angliavandeniai" as "Angllavandeniai".
        return w.count >= 6 ? beginnings.first { b in b.0.count >= 6 && isNear(Array(w.prefix(b.0.count)), Array(b.0)) }?.1 : nil
    }
    private static func isNear(_ a: [Character], _ b: [Character]) -> Bool { a.count == b.count && zip(a, b).filter { $0 != $1 }.count <= 1 }

    static func isServing(_ w: String) -> Bool { ["porcij", "порци", "serving", "portion", "porcj", "portsjon"].contains(where: w.hasPrefix) }
    /// "Grynasis kiekis 100 g", "Масса нетто 180 г": what the pack weighs, not what the numbers are for.
    static func isNetWeight(_ w: String) -> Bool {
        w.hasPrefix("gryn") || ["neto", "netto", "нетто", "net", "масса", "вес", "masa", "waga", "svoris", "weight", "inhalt", "fullmenge"].contains(w)
    }
    static let percentHeaders: Set<String> = ["ri", "rws", "gda", "nrv", "rm", "rmv", "rwo", "rws*", "dv", "%"]
}
