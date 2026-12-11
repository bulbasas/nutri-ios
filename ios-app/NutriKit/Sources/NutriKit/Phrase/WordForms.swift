import Foundation

/// Enough grammar to find "Творог" by "творога" and "Varškė" by "varškės". The server's search looks for parts of words, so the stem of a word
/// finds every form of it. Works on folded words (no diacritics, lower case, "й" is "и").
enum WordForms {
    static func isCyrillic(_ w: String) -> Bool { w.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) } }

    /// Latin words are read as Lithuanian unless the app is in English.
    static func stem(_ word: String, _ language: AppLanguage) -> String {
        if let known = irregular[word] { return known }
        if word.contains(where: \.isNumber) { return word }
        if isCyrillic(word) { return russian(word) }
        return language == .en ? english(word) : lithuanian(word)
    }
    /// Every reading of the word: names of foods come in any of the languages.
    static func stems(_ word: String) -> Set<String> {
        if let known = irregular[word] { return [known] }
        if word.contains(where: \.isNumber) { return [word] }
        return isCyrillic(word) ? [russian(word)] : [lithuanian(word), english(word)]
    }

    /// Forms the endings below do not bring together, and words whose stem would catch something else ("печенье" and "печень").
    private static let irregular: [String: String] = {
        var d: [String: String] = [:]
        // Never change, and cut off they would catch too much.
        for w in split("кофе какао киви авокадо манго суши пюре филе чили спагетти avokado kivi mango tofu") { d[w] = w }
        for line in """
        чаи: чаи чая чаю чаем чаек чаику
        яиц: яицо яица яиц яицу яицом яицами яичко яичка яичек
        сливк: сливки сливок сливками сливкам
        огур: огурец огурца огурцы огурцов огурцом огурчик огурчика огурчики огурчиков
        перец: перец перца перцы перцев перцем
        печенье: печенье печенья печеньем печенью печенек печенька печеньки печеньку
        кури: курица курицы курицу курицеи куриц кура куры курочка курочки курочку
        картош: картошка картошки картошку картошкои картошек картошечка
        греч: гречка гречки гречку гречкои греча гречи гречу
        овсян: овсянка овсянки овсянку овсянкои
        пшен: пшенка пшенки пшенку
        перлов: перловка перловки перловку
        манн: манка манки манку манкои
        сосис: сосиска сосиски сосиску сосисок сосисками
        сардел: сарделька сардельки сардельку сарделек
        блин: блин блина блины блинов блинчик блинчика блинчики блинчиков блинами блинчиками
        орех: орех ореха орехи орехов орехами орешек орешка орешки орешков
        творо: творожок творожка творожку
        alu: alus alaus alu alui
        vand: vanduo vandens vandeni vandeniu
        med: medus medaus medu medumi
        cookie: cookie cookies
        brownie: brownie brownies
        smoothie: smoothie smoothies
        pie: pie pies
        rice: rice
        cheese: cheese cheeses
        """.split(separator: "\n") {
            let p = line.split(separator: ":")
            for w in p[1].split(separator: " ") { d[String(w)] = String(p[0]) }
        }
        return d
    }()

    /// Another word for the same food in the catalogues.
    static let synonyms: [String: String] = ["помидор": "томат", "томат": "помидор", "картош": "картоф", "семг": "лосос", "лосос": "семг", "творо": "творог", "круасан": "круассан"]

    private static let russianEndings = split("""
    иями ьями ями ами иях ьях ях ах ием ьем иеи ого его ому ему ыми ими ая яя ое ее ые ие ыи ии ои еи ых их ую юю ым им ом ем ов ев ам ям ою ею
    ья ье ьи ью ия ию а я о е у ю ы и ь
    """)
    private static func russian(_ w: String) -> String { strip(w, russianEndings) }

    private static let lithuanianEndings = split("""
    iuose uose ese ose yse iomis omis emis imis umis iais ais ioms oms ems ims iams ams iaus aus iui umi imi ies ius iai ios iam iem iu io ia ui
    us es os as is ys ai ei au e a o u i y
    """)
    private static func lithuanian(_ w: String) -> String {
        for e in lithuanianEndings where w.hasSuffix(e) && w.count - e.count >= 3 {
            var s = String(w.dropLast(e.count))
            // sulčių - sultys, žodžių - žodis.
            if e.hasPrefix("i"), e.count > 1, e != "is", e != "ies", e != "imi", e != "ims", e != "imis" {
                if s.hasSuffix("dz") { s = String(s.dropLast()) } else if s.hasSuffix("c"), s.count >= 4 { s = String(s.dropLast()) + "t" }
            }
            return s
        }
        return w
    }

    private static func english(_ w: String) -> String {
        func cut(_ n: Int) -> String { String(w.dropLast(n)) }
        if w.count >= 6, w.hasSuffix("ies") { return cut(3) }
        if w.count >= 5, w.hasSuffix("y"), let before = w.dropLast().last, !"aeiou".contains(before) { return cut(1) }
        if w.count >= 5, ["oes", "shes", "ches", "xes", "sses"].contains(where: w.hasSuffix) { return cut(2) }
        if w.count >= 4, w.hasSuffix("s"), !["ss", "us", "is"].contains(where: w.hasSuffix) { return cut(1) }
        return w
    }

    private static func split(_ s: String) -> [String] { s.split { $0.isWhitespace }.map(String.init).sorted { $0.count > $1.count } }
    /// At least three letters of the word stay.
    private static func strip(_ w: String, _ endings: [String]) -> String {
        for e in endings where w.hasSuffix(e) && w.count - e.count >= 3 { return String(w.dropLast(e.count)) }
        return w
    }

    /// "творожк" and "творожок", "сосиск" and "сосисок" share this: without the last consonant of a pair.
    static func root(_ stem: String) -> String? {
        let c = Array(stem)
        guard c.count >= 5, "кц".contains(c[c.count - 1]), !"аеиоуыэюя".contains(c[c.count - 2]) else { return nil }
        return String(c.dropLast())
    }

    /// "куриная", "варёных", "сливочного". Only Russian: there an adjective is told by its ending.
    static func isAdjective(_ w: String) -> Bool {
        guard isCyrillic(w), w.count >= 5, irregular[w] == nil else { return false }
        return ["ая", "яя", "ое", "ее", "ые", "ыи", "ого", "его", "ому", "ему", "ых", "ую", "юю", "ыми"].contains(where: w.hasSuffix)
            || (["ии", "их", "ие", "им", "ои", "еи"].contains(where: w.hasSuffix) && ["н", "к", "ск", "ш", "в"].contains { w.dropLast(2).hasSuffix($0) } && w.count >= 6)
            && !["ки", "ции", "гречкои", "говядинои", "свининои"].contains(where: w.hasSuffix)
    }
    /// The word that names the food: in Russian the first that is not an adjective ("варёные яйца"), in Lithuanian and English the last
    /// ("vištienos krūtinėlė", "chicken soup").
    static func head(_ words: [String]) -> String? {
        let named = words.filter { !$0.contains(where: \.isNumber) }, kind = named.filter { !["zero", "light", "lite", "diet", "free", "bio", "eko", "organic"].contains($0) }
        let w = kind.isEmpty ? named : kind
        guard let first = w.first else { return words.first }
        return isCyrillic(first) ? w.first { !isAdjective($0) } ?? first : w.last
    }

    /// The head of a whole name: what stands before "с", "with", "без": "sumuštinis su sūriu" is a "sumuštinis".
    static func head(ofName name: String) -> String? {
        let all = TextNormalizer.words(name)
        let front = all.prefix { !PhraseLexicon.with.contains($0) && !PhraseLexicon.without.contains($0) && !["из", "is", "from"].contains($0) }
        return head(content(front.joined(separator: " "))) ?? head(content(name))
    }
    /// The part of a word that all its forms have in common, for a search that looks inside words: "varškėčių" and "varškėtis" share "varske".
    static func searchStem(_ word: String, _ language: AppLanguage) -> String {
        let s = stem(word, language)
        return s.count > 3 && s.hasSuffix("t") && !word.hasPrefix(s) ? String(s.dropLast()) : s
    }

    /// Words that say which food it is: without "with", "of", sizes and what is absent ("без сахара").
    static func content(_ name: String) -> [String] {
        var out: [String] = []
        var isAbsent = false, skip = false
        for w in TextNormalizer.words(joinedPercents(name)) {
            if skip { skip = false; isAbsent = true; continue }
            // "без сахара и молока"
            if PhraseLexicon.without.contains(w) || (isAbsent && PhraseLexicon.and.contains(w)) { skip = true; continue }
            isAbsent = false
            if PhraseLexicon.searchStop.contains(w) || PhraseLexicon.size(w) != nil || PhraseLexicon.isFillingWord(w) { continue }
            out.append(w)
        }
        return out
    }

    /// "1,5 %", "1.5%" and "1,50 %" are one word: "1.5%".
    private static func joinedPercents(_ s: String) -> String {
        guard s.contains("%") else { return s }
        return s.replacingOccurrences(of: #"(\d)\s*[,.]\s*(\d+)\s*%"#, with: "$1.$2%", options: .regularExpression)
            .replacingOccurrences(of: #"(\d)\s+%"#, with: "$1%", options: .regularExpression)
            .replacingOccurrences(of: #"(\.\d*?)0+%"#, with: "$1%", options: .regularExpression)
            .replacingOccurrences(of: ".%", with: "%")
    }

    /// What to ask the search, the surest first: the words as they are, their stems, other words for the same, the main word alone.
    static func searchQueries(_ name: String, _ language: AppLanguage) -> [String] {
        let words = content(name)
        let known = words.filter { !$0.contains("%") }
        guard !words.isEmpty else { return [TextNormalizer.clean(name, max: 100)] }
        // Names write "1,5 %", "1,5%" or "3.25%", and the server looks for every piece by itself: only the digits are in all of them.
        func digits(_ w: String) -> String { w.contains("%") ? w.map { $0.isNumber ? String($0) : " " }.joined().trimmingCharacters(in: .whitespaces) : w }
        let stems = known.map { stem($0, language) }, forms = known.map { searchStem($0, language) }
        var q = [words.map(digits).joined(separator: " "), (forms + words.filter { $0.contains("%") }.map(digits)).joined(separator: " "), forms.joined(separator: " ")]
        if stems.contains(where: { synonyms[$0] != nil }) { q.append(stems.map { synonyms[$0] ?? $0 }.joined(separator: " ")) }
        if case let roots = forms.map({ root($0) ?? $0 }), roots != forms { q.append(roots.joined(separator: " ")) }
        if known.count > 1, let h = head(ofName: name) { q.append(searchStem(h, language)) }
        var seen = Set<String>()
        return q.filter { $0.count >= 2 && seen.insert($0).inserted }
    }
}

/// Puts the foods the search has found in order for what was said, and tells whether the first one is certain enough to be ticked by itself.
enum FoodMatcher {
    struct Match {
        var food: Food; var score: Double; var isOwn: Bool
        /// It is what was said, only the kind after the comma differs: "Молоко 0,5 %" for "молоко", but not "Какао-масло" for "масло".
        var isKind = false
        var isSure = false
    }

    /// `own`: foods the person has eaten before, besides those that say so themselves.
    static func rank(_ foods: [Food], for name: String, own: Set<String> = [], isOwn: Bool = false) -> [Match] {
        let wanted = WordForms.content(name)
        var seen = Set<String>()
        let all = foods.filter { seen.insert($0.id).inserted }.enumerated().map { i, f in
            (i, match(f, wanted, isOwn || own.contains(f.id) || f.isMine || (f.timesLogged ?? 0) > 0))
        }
        // Equal ones stay in the server's order: own foods and those eaten most come first there.
        return all.sorted { $0.1.score == $1.1.score ? $0.0 < $1.0 : $0.1.score > $1.1.score }.map(\.1)
    }

    private static func match(_ food: Food, _ wanted: [String], _ isOwn: Bool) -> Match {
        let name = WordForms.content(food.name)
        guard !wanted.isEmpty, !name.isEmpty else { return Match(food: food, score: 0, isOwn: isOwn) }
        let best = wanted.map { w in name.map { likeness(w, $0) }.max() ?? 0 }
        func isSaid(_ n: String) -> Bool { wanted.contains { likeness($0, n) >= 0.9 } }
        // "Творог 5 % (Рокишкис)", "Egg, whole, raw": what the food is stands before the comma, the bracket and the numbers.
        let front = String(food.name.prefix { !",(0123456789%".contains($0) })
        let others = TextNormalizer.words(front).filter { !PhraseLexicon.searchStop.contains($0) && !isSaid($0) && !WordForms.isAdjective($0) }.count
        // "Молоко козье", "Egg, yolk, dried", "Курица (старая)": kinds nobody means without saying so.
        let isEgg = wanted.contains(where: PhraseLexicon.isEgg)
        let isOdd = name.contains { n in (odd.contains { $0.hasPrefix("=") ? n == $0.dropFirst() : n.hasPrefix($0) } || (isEgg && n == "white")) && !isSaid(n) }
        let headFits = WordForms.head(ofName: front).map(isSaid) ?? false
        let score = best.reduce(0, +) / Double(wanted.count) - 0.06 * Double(min(others, 4)) + (headFits ? 0.1 : -0.2) + (isOwn ? 0.05 : 0)
            - (isOdd && !isOwn ? 0.15 : 0) - (food.per100.kcal == nil ? 0.2 : 0)
        // A percentage or a brand the person named must be there too.
        let isKind = best.allSatisfy { $0 >= 0.9 } && headFits && (isOwn || !isOdd) && food.per100.kcal != nil
        let isWhole = TextNormalizer.words(front).allSatisfy { PhraseLexicon.searchStop.contains($0) || isSaid($0) }
        // Of a "salad" nobody knows what is in it.
        let isVague = wanted.count == 1 && ["салат", "salot", "misrain", "salad"].contains { wanted[0].hasPrefix($0) }
        return Match(food: food, score: score, isOwn: isOwn, isKind: isKind && isWhole, isSure: isKind && (isOwn || (others == 0 && !isVague)))
    }
    private static let odd = ["сух", "сушен", "порош", "коз", "овеч", "утин", "гусин", "стар", "детск", "сублимир", "молот", "растворим", "консерв", "заморож", "=листья",
                              "dziovint", "milteli", "ozk", "aviu", "avie", "anti", "zasu", "sena", "konserv", "saldyt", "=malta", "tirp", "=sausa", "=sausas", "=sausi", "=lapai",
                              "canned", "frozen", "syrup", "sweetened", "dried", "dry", "powder", "dehydrated", "goat", "sheep", "duck", "goose", "babyfood", "yolk", "substitute", "imitation", "unprepared", "ground", "instant", "condensed"]

    private static func isCyrillicPair(_ a: String, _ b: String) -> Bool { WordForms.isCyrillic(a) && WordForms.isCyrillic(b) }
    /// 1: the same word in any form; 0.9: another word for the same; less: related.
    static func likeness(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        if a.contains("%") || b.contains("%") { return 0 }
        let x = WordForms.stems(a), y = WordForms.stems(b)
        if !x.isDisjoint(with: y) { return 1 }
        for s in x {
            if let other = WordForms.synonyms[s], y.contains(where: { $0.hasPrefix(other) }) { return 0.9 }
            for t in y {
                let short = min(s.count, t.count), common = zip(s, t).prefix { $0 == $1 }.count
                // "barščiai" is not "bars".
                if short >= 4, common == short { return short >= 5 || max(s.count, t.count) == short + 1 && isCyrillicPair(s, t) ? 0.8 : 0.5 }
                if common >= max(4, Int((0.75 * Double(short)).rounded(.up))) { return 0.6 }
            }
        }
        return 0
    }
}
