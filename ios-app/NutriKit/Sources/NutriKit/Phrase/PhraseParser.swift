import Foundation

/// Reads "200 г творога, 2 яйца и кофе на завтрак" without any AI: on every iPhone, offline, in Russian, Lithuanian and English at once.
/// "2 eggs", "a glass of milk" and a food without any amount ("банан": one piece, "кофе": a cup) get a usual weight, marked `.typical`,
/// for the person to check. Where neither the table nor the product knows a weight, `grams == nil` and the person says it.
public enum PhraseParser {
    /// Longer texts are cut off.
    public static let maxLength = 2000
    static let maxItems = 40

    /// No food is chosen yet: call `FoodLogDraft.findFoods`. An empty draft: nothing in the text looks like food.
    public static func draft(from text: String, language: AppLanguage) -> FoodLogDraft {
        var r = PhraseReader(language)
        r.read(PhraseLexer.tokens(text, language))
        return FoodLogDraft(items: r.foods.prefix(maxItems).map { $0.item(language) }, source: .search, dayOffset: r.dayOffset)
    }
}

/// An amount while it is being read.
struct SpokenAmount {
    var count: Double?
    var unit: PhraseLexicon.UnitWord?
    /// The unit as it was said. A Lithuanian one may stand after its food: "2 duonos riekės".
    var unitKey: String?
    var size: PhraseAmount.Size?
    var isApproximate = false
    /// "стакан кефира": one, though no number was said.
    var isImplicit = false
    /// "несколько": some, nobody knows how many.
    var isVague = false
    /// "по 60 г", "60 g each".
    var isEach = false
    /// "0,5" in digits: of a drink these are litres.
    var isDecimal = false
    /// "ложка", not said which.
    var isPlainSpoon = false
    /// "300 ккал", said by the person.
    var kcal: Double?

    var isExact: Bool { count != nil && (unit?.unit == .gram || unit?.unit == .milliliter) }
    var isBare: Bool { count != nil && unit == nil }

    /// Two amounts of one food: "2 порции по 150 г", "1 порция 250 г", "2 [duonos] riekės".
    func merged(with b: SpokenAmount) -> SpokenAmount {
        var r = merging(b)
        r.kcal = kcal ?? b.kcal
        return r
    }
    private func merging(_ b: SpokenAmount) -> SpokenAmount {
        guard let mine = count else { return b.count == nil && !b.isVague ? self : b }
        guard let other = b.count else { return self }
        let (times, one) = isExact && !b.isExact ? (b, self) : (self, b)
        func multiplied() -> SpokenAmount {
            var r = one
            r.count = mine * other
            r.isApproximate = isApproximate || b.isApproximate
            r.isImplicit = false
            return r
        }
        if isEach || b.isEach { return multiplied() }
        if isExact != b.isExact {
            // "2 банки 330 мл" are 660 ml, "2 котлеты 160 г" weigh 160 g together.
            if let u = times.unit?.unit, [.bottle, .can, .pack].contains(u), times.count != 1 { return multiplied() }
            return one
        }
        if isBare, b.isImplicit {
            var r = b
            r.count = mine; r.isImplicit = false; r.isApproximate = isApproximate; r.size = size ?? b.size
            return r
        }
        return isImplicit && b.isBare ? b.merging(self) : self
    }

    /// The final reading, now that the food is known: "творог 200" are grams, "яйца 2" pieces.
    func phrase(_ name: String) -> PhraseAmount? {
        guard let n = count, n > 0 else { return nil }
        guard var u = unit else {
            if isDecimal, size == nil, n <= 2, TypicalWeights.comesInBottles(name) { return PhraseAmount(count: n * 1000, unit: .milliliter, isApproximate: true) }
            if size == nil, n > 30 || (n > 5 && !TypicalWeights.hasPiece(name)) {
                return PhraseAmount(count: n, unit: TypicalWeights.isDrink(name) ? .milliliter : .gram, isApproximate: true)
            }
            return PhraseAmount(count: n, unit: .piece, size: size, isApproximate: isApproximate)
        }
        // "2 ст. молока" is a glass, "2 ст. сахара" a spoon.
        // Sugar goes into tea with a teaspoon.
        if isPlainSpoon, TypicalWeights.isSugar(name) { u = .init(unit: .teaspoon, milliliters: 5) }
        if unitKey == "ст", !TypicalWeights.isDrink(name) { u = .init(unit: .tablespoon, milliliters: 15) }
        return PhraseAmount(count: (n * u.factor * 1000).rounded() / 1000, unit: u.unit, unitMilliliters: u.milliliters, size: size, isApproximate: isApproximate)
    }
}

struct SpokenFood {
    var words: [PhraseWord]
    var amount: SpokenAmount?
    var meal: Meal?
    /// Joined by "and" to the one before: "хлеб и сыр по 50 г".
    var isJoined = false
    /// Put into the drink before it: "кофе с молоком", "чай с лимоном и мёдом".
    var isAdded = false

    var name: String { words.map(\.raw).joined(separator: " ") }

    func item(_ language: AppLanguage) -> FoodLogDraft.Item {
        // No number, no calories, not even "some": a usual amount, to be checked.
        let isUnsaid = amount?.count == nil && amount?.kcal == nil && amount?.isVague != true
        var item = FoodLogDraft.Item(name: name, grams: nil, estimate: amount?.kcal.map { Nutrients(kcal: $0) },
                                     amount: isUnsaid ? .assumed(name, isAdded: isAdded) : amount?.phrase(name), meal: meal,
                                     searchQueries: WordForms.searchQueries(name, language))
        item.weigh()
        return item
    }
}

struct PhraseReader {
    let language: AppLanguage
    private(set) var foods: [SpokenFood] = []
    private(set) var dayOffset: Int?

    private typealias Lex = PhraseLexicon
    private enum Event { case food(Int), meal(Meal, PhraseWord), stop }
    private var events: [Event] = []
    /// An amount that came before any food: "200 г, творог".
    private var orphan: SpokenAmount?
    private var t: [PhraseToken] = []

    private enum Element {
        case word(PhraseWord)
        case amount(SpokenAmount)
        case and(PhraseWord), with(PhraseWord)
        case times, each, stop
        case meal(Meal, PhraseWord)
        var word: PhraseWord? { if case .word(let w) = self { w } else { nil } }
    }
    private enum Part {
        case name([PhraseWord])
        case amount(SpokenAmount)
        var name: [PhraseWord]? { if case .name(let w) = self { w } else { nil } }
        var amount: SpokenAmount? { if case .amount(let a) = self { a } else { nil } }
    }

    init(_ language: AppLanguage) { self.language = language }

    mutating func read(_ tokens: [PhraseToken]) {
        t = tokens
        var run: [Element] = []
        var joined = false, isFilled = false
        /// The foods now go into a drink: "кофе с молоком и сахаром".
        var isAdding = false
        let all = elements()
        for (k, e) in all.enumerated() {
            let next = k + 1 < all.count ? all[k + 1].word : nil
            switch e {
            case .and(let w):
                if let next, let last = run.last?.word {
                    // "кофе без сахара и молока"
                    let isWithout = run.count >= 2 && run[run.count - 2].word.map { Lex.without.contains($0.key) } ?? false
                    if Lex.isPair(last.key, next.key) || (isFilled && isFilling(next)) || (isWithout && (Lex.isGenitive(next.key) || language == .en)) {
                        run.append(.word(w))
                        continue
                    }
                }
                finish(run, joined, isAdding); run = []; joined = true; isFilled = false
                // "кофе с молоком и сахаром", but "кофе с молоком и булочка".
                isAdding = isAdding && next.map(isFilling) ?? false
            case .with(let w):
                // "бутерброд с сыром" is one food, "чай с сахаром" two.
                if let next, let dish = run.compactMap(\.word).first(where: { Lex.isFilledDish($0.key) }), !Lex.isServed(dish.key, with: next.key) {
                    isFilled = true
                    run.append(.word(w))
                    continue
                }
                finish(run, joined, isAdding); run = []; joined = true; isFilled = false
                isAdding = isAdding || foods.last.map { TypicalWeights.isDrink($0.name) } ?? false
            case .stop:
                finish(run, joined, isAdding); run = []; joined = false; isFilled = false; isAdding = false
                events.append(.stop)
            case .meal(let m, let w):
                finish(run, joined, isAdding); run = []; joined = false; isFilled = false; isAdding = false
                events.append(.meal(m, w))
            default: run.append(e)
            }
        }
        finish(run, joined, isAdding)
        setMeals()
    }
    /// "сэндвич с сыром и ветчиной" is one thing, "сэндвич с сыром и кофе" two.
    private func isFilling(_ w: PhraseWord) -> Bool {
        let isEnglish = language == .en && w.raw.unicodeScalars.allSatisfy { $0.value < 128 }
        return isEnglish ? !Lex.isDrink(w.key) : Lex.isInstrumental(w.raw, w.key)
    }

    // MARK: Tokens to elements

    private func key(_ i: Int) -> String? { if i >= 0, i < t.count, case .word(let w) = t[i] { w.key } else { nil } }

    private mutating func elements() -> [Element] {
        var out: [Element] = []
        var i = 0
        func dropPrepositions() { while let w = out.last?.word, Lex.mealPrepositions.contains(w.key) { out.removeLast() } }
        while i < t.count {
            let isStart = switch out.last { case nil, .and, .with, .stop, .meal: true; default: false }
            if let (a, next) = amount(i, isStart: isStart) {
                out.append(.amount(a))
                i = next
                continue
            }
            if case .stop = t[i] { out.append(.stop) }
            if case .word(let w) = t[i] {
                let next = key(i + 1)
                if let d = Lex.days[w.key] { dayOffset = dayOffset ?? d; dropPrepositions() }
                else if let m = Lex.meals[w.key], !(out.last?.word.map { Lex.notMealBefore.contains($0.key) } ?? false), !(next.map(Lex.notMealAfter.contains) ?? false) {
                    dropPrepositions()
                    out.append(.meal(m, w))
                }
                else if Lex.with.contains(w.key) || Lex.without.contains(w.key), next.map(Lex.heaped.contains) ?? false { i += 1 }
                else if Lex.and.contains(w.key) { out.append(.and(w)) }
                else if Lex.with.contains(w.key) { out.append(.with(w)) }
                else if Lex.times.contains(w.key) { out.append(.times) }
                else if Lex.each.contains(w.key) { out.append(.each) }
                else if Lex.breaks.contains(w.key) { out.append(.stop) }
                else if !Lex.approximate.contains(w.key) { out.append(.word(w)) }
            }
            i += 1
        }
        return out
    }

    // MARK: Amounts

    /// The number at `i`, in digits or words, and where it ends.
    private func number(_ i: Int) -> (value: Double, next: Int, isApproximate: Bool)? {
        guard i < t.count else { return nil }
        var v: Double, j = i + 1, isApproximate = false
        if case .number(let n, let a) = t[i] { v = n; isApproximate = a } else {
            guard let w = key(i) else { return nil }
            if Lex.oneAndHalf.contains(w) { v = 1.5 }
            else if let f = Lex.fractions[w] {
                // "half a cup", "half of the pizza"
                while let k = key(j), Lex.articles.contains(k) || k == "of" || k == "the" { j += 1 }
                return (f, j, false)
            }
            else if let m = Lex.multipliers[w] { v = m }
            else if let n = Lex.numbers[w] {
                v = n
                var last = n
                // "двести пятьдесят", "one hundred and five"
                while let k = key(j) {
                    let skip = k == "and" && last >= 100 ? 1 : 0
                    guard let w = key(j + skip), let n = Lex.numbers[w], (last >= 100 && n < 100) || (last >= 20 && last < 100 && n < 10) else { break }
                    v += n; last = n; j += 1 + skip
                }
                // "два три яйца"
                if v < 10, let k = key(j), let n = Lex.numbers[k], n == v + 1 { v += 0.5; j += 1; isApproximate = true }
            }
            else if Lex.articles.contains(w), let k = key(j), k != "s" {
                if Lex.numbers[k] != nil || Lex.fractions[k] != nil || Lex.multipliers[k] != nil { return number(j) }
                guard !Lex.vague.contains(k), language == .en || Lex.isEnglishUnit(k) else { return nil }
                v = 1
            }
            else if Lex.wholeWords.contains(w), key(j) != nil { v = 1 }
            else { return nil }
        }
        if let k = key(j), let f = Lex.fractions[k], f != 0.5, v == v.rounded(), v >= 1, v < 10 { return (v * f, j + 1, isApproximate) } // "две трети"
        if let k = key(j), let m = Lex.multipliers[k], v < m { // "two dozen", "du šimtai penkiasdešimt"
            v *= m; j += 1
            let skip = key(j) == "and" ? 1 : 0
            if m >= 100, let k = key(j + skip), let rest = Lex.numbers[k], rest < m, let n = number(j + skip) { v += n.value; j = n.next }
        }
        // "два с половиной", "du su puse", "two and a half"
        if let a = key(j), Lex.and.contains(a) || Lex.with.contains(a), v == v.rounded() {
            let skip = key(j + 1).map(Lex.articles.contains) ?? false ? 2 : 1
            if let k = key(j + skip), let f = Lex.fractions[k], isHalfOnly(j + skip + 1) { return (v + f, j + skip + 1, isApproximate) }
        }
        return (v, j, isApproximate)
    }
    /// "2 с половиной ложки", but "2 яйца и половина банана" never gets here, and "2 и половина банана" is too odd to care.
    private func isHalfOnly(_ j: Int) -> Bool { key(j).map { Lex.numbers[$0] == nil } ?? true }

    /// An amount with its unit: "2 чайные ложки", "около 200 г", "half a cup of", "большая тарелка", "грамм 200", "по 60 г".
    private func amount(_ i: Int, isStart: Bool) -> (SpokenAmount, Int)? {
        var a = SpokenAmount(), j = i
        if let k = key(j), Lex.times.contains(k) || Lex.each.contains(k), number(j + 1) != nil { a.isEach = true; j += 1 }
        while let k = key(j), Lex.approximate.contains(k) { a.isApproximate = true; j += 1 }
        if let n = number(j) {
            if case .number(let v, _) = t[j] { a.isDecimal = v == n.value && v != v.rounded() }
            a.count = n.value; a.isApproximate = a.isApproximate || n.isApproximate
            j = n.next
        } else if let k = key(j), Lex.vague.contains(k) || (Lex.articles.contains(k) && key(j + 1).map(Lex.vague.contains) ?? false) {
            while let k = key(j), Lex.vague.contains(k) || Lex.articles.contains(k) { j += 1 }
            a.isVague = true
        } else if let k = key(j), let u = Lex.unit(k), u.unit == .gram, let n = number(j + 1), key(n.next).flatMap(Lex.unit) == nil {
            return (SpokenAmount(count: n.value, unit: u, unitKey: k, isApproximate: true), n.next) // "грамм двести"
        }
        if let n = a.count, let k = key(j), Lex.calories.contains(k) { return (SpokenAmount(isApproximate: a.isApproximate, kcal: n), j + 1) }

        let isSaid = a.count != nil || a.isVague
        // The words between the number and the unit: "2 большие столовые ложки".
        var k = j, size: PhraseAmount.Size?, spoon: PhraseUnit?
        while let w = key(k), Lex.size(w) != nil || Lex.isFillingWord(w) { size = Lex.size(w) ?? size; k += 1 }
        let afterSize = k
        if let w = key(k), let kind = Lex.spoonKind(w), let u = key(k + 1).flatMap(Lex.unit), [.teaspoon, .tablespoon].contains(u.unit) { spoon = kind; k += 1 }
        if isSaid, let w = key(k), let w2 = key(k + 1), let s = Lex.shortSpoon(w, w2) {
            a.unit = .init(unit: s, milliliters: Lex.milliliters(s)); a.unitKey = w2; a.size = size
            return (a, afterOf(k + 2))
        }
        if let w = key(k), var u = Lex.unit(w), isSaid || isUnitAlone(w, u, next: key(k + 1), isStart: isStart) {
            k += 1
            if [.teaspoon, .tablespoon].contains(u.unit) {
                if spoon == nil, let w = key(k), let kind = Lex.spoonKind(w) { spoon = kind; k += 1 } // "ложка чайная"
                a.isPlainSpoon = spoon == nil && u.unit == .tablespoon && !w.hasPrefix("tb") && !w.hasPrefix("table") && w != "стл" && w != "s"
                if let s = spoon { u = s == .scoop ? .init(unit: .scoop) : .init(unit: s, milliliters: Lex.milliliters(s)) }
            }
            if !isSaid { a.count = 1; a.isImplicit = true }
            a.unit = u; a.unitKey = w; a.size = size
            return (a, afterOf(k))
        }
        if isSaid {
            // "2 больших яйца": the size is of the pieces. Without a count it stays in the name.
            if a.count != nil { a.size = size; j = afterSize }
            return (a, afterOf(j))
        }
        // "большая пицца" is one; of "большие яблоки" nobody knows how many.
        if let size, let w = key(i), afterSize == i + 1, Lex.isSingular(w), let food = key(afterSize), Lex.meals[food] == nil {
            return (SpokenAmount(count: 1, size: size, isApproximate: true), afterSize)
        }
        return nil
    }
    private func afterOf(_ j: Int) -> Int { key(j) == "of" ? j + 1 : j }
    /// "стакан кефира", "cup of tea", but not "protein bar" and not "л".
    private func isUnitAlone(_ w: String, _ u: PhraseLexicon.UnitWord, next: String?, isStart: Bool) -> Bool {
        if u.needsNumber { return false }
        return !Lex.isEnglishUnit(w) || next == "of" || (isStart && next != nil && Lex.unitsAtStart.contains(w))
    }

    // MARK: Elements to foods

    /// One run: no commas and no "and" inside. Amounts stand before or after their foods, and a dictated phrase has several in a row.
    private mutating func finish(_ run: [Element], _ joined: Bool, _ isAdded: Bool) {
        var p = parts(run)
        joinEggs(&p)
        // Names that were only small words vanish, and two names may meet.
        p = p.compactMap { part in
            guard let w = part.name else { return part }
            let n = trimmed(w)
            return n.isEmpty ? nil : .name(n)
        }.reduce(into: []) { out, part in
            if let a = out.last?.name, let b = part.name { out[out.count - 1] = .name(a + b) } else { out.append(part) }
        }
        bringUnitsForward(&p)
        mergeAmounts(&p)
        var isJoined = joined
        for s in pieces(p) {
            let names = s.compactMap(\.name), amounts = s.compactMap(\.amount)
            if names.isEmpty { attach(amounts[0]); continue }
            for (k, n) in names.enumerated() {
                var a: SpokenAmount?
                if s[0].amount != nil {
                    a = amounts.indices.contains(k) ? amounts[k] : nil
                    // One more amount at the end: "2 котлеты 160 г".
                    if k == names.count - 1, amounts.count > names.count { a = a?.merged(with: amounts[k + 1]) }
                } else if amounts.count == names.count || amounts.isEmpty || !isAmountFirst(amounts[0], names[1]) {
                    a = amounts.indices.contains(k) ? amounts[k] : nil
                } else {
                    a = k == 0 ? nil : amounts[k - 1]
                }
                if a == nil { a = orphan; orphan = nil }
                foods.append(SpokenFood(words: n, amount: a, isJoined: isJoined, isAdded: isAdded))
                events.append(.food(foods.count - 1))
                isJoined = false
            }
        }
        shareAmount()
    }
    private func parts(_ run: [Element]) -> [Part] {
        var p: [Part] = []
        var isEach = false
        for e in run {
            switch e {
            case .word(let w):
                if let n = p.last?.name { p[p.count - 1] = .name(n + [w]) } else { p.append(.name([w])) }
            case .amount(var a):
                a.isEach = a.isEach || isEach
                isEach = false
                p.append(.amount(a))
            case .times: isEach = true
            case .each:
                if var a = p.last?.amount { a.isEach = true; p[p.count - 1] = .amount(a) }
            default: break
            }
        }
        return p
    }
    private func trimmed(_ words: [PhraseWord]) -> [PhraseWord] {
        var w = words[...]
        while let f = w.first, Lex.filler.contains(f.key) { w.removeFirst() }
        while let l = w.last, Lex.filler.contains(l.key) { w.removeLast() }
        return w.contains { $0.key.count > 1 && $0.key.contains(where: \.isLetter) } ? Array(w) : []
    }
    /// "яичница из 2 яиц": one dish, counted in eggs.
    private func joinEggs(_ p: inout [Part]) {
        guard p.count >= 3 else { return }
        for k in 0..<(p.count - 2) {
            if let a = p[k].name, a.count > 1, ["из", "is", "from", "of"].contains(a[a.count - 1].key), let n = p[k + 1].amount, n.isBare,
               let b = p[k + 2].name, Lex.isEgg(b[0].key) {
                p.replaceSubrange(k...(k + 2), with: [.name(a + b), .amount(n)])
                return
            }
        }
    }
    /// "2 duonos riekės", "pusė kefyro stiklinės": the unit stands behind a genitive.
    private func bringUnitsForward(_ p: inout [Part]) {
        var k = 0
        while k + 2 < p.count {
            if let n = p[k].amount, n.isBare || n.isVague, let w = p[k + 1].name, let u = p[k + 2].amount, u.isImplicit, let unit = u.unitKey,
               !Lex.isEnglishUnit(unit), !WordForms.isCyrillic(unit), Lex.isGenitive(w[w.count - 1].key) {
                p.replaceSubrange(k...(k + 2), with: [.amount(n.isVague ? n : n.merged(with: u)), .name(w)])
            }
            k += 1
        }
    }
    /// Two amounts side by side are of one food ("1 порция 250 г"), unless each has a food of its own ("творог 200 г 2 яйца").
    private func mergeAmounts(_ p: inout [Part]) {
        var k = 0
        while k + 1 < p.count {
            if let a = p[k].amount, let b = p[k + 1].amount {
                let names = p.filter { $0.name != nil }.count
                let isOne = a.isEach || b.isEach || a.count == nil || b.count == nil || k == 0 || k + 2 == p.count || p.count - names > names
                if isOne { p.replaceSubrange(k...(k + 1), with: [.amount(a.merged(with: b))]); continue }
            }
            k += 1
        }
    }
    /// Cuts between two amounts that are left.
    private func pieces(_ p: [Part]) -> [[Part]] {
        var out: [[Part]] = []
        for x in p {
            if out.isEmpty || (x.amount != nil && out[out.count - 1].last?.amount != nil) { out.append([]) }
            out[out.count - 1].append(x)
        }
        return out
    }
    /// "кофе 2 яйца", "кофе 200 г творога" against "творог 200 г яйцо": whose is the amount in the middle?
    private func isAmountFirst(_ a: SpokenAmount, _ next: [PhraseWord]) -> Bool {
        if a.isBare { return a.count! <= 30 }
        return Lex.isGenitive(next[0].key) || (language == .en && !WordForms.isCyrillic(next[0].key))
    }
    /// An amount on its own: "творог, 200 г", "обед 600 ккал".
    private mutating func attach(_ a: SpokenAmount) {
        if a.kcal != nil, case .meal(let m, let w)? = events.last {
            foods.append(SpokenFood(words: [w], amount: a, meal: m))
            events.append(.food(foods.count - 1))
        } else if let last = foods.indices.last {
            foods[last].amount = foods[last].amount.map { $0.merged(with: a) } ?? a
            shareAmount()
        } else {
            orphan = a
        }
    }
    /// "хлеб и сыр по 50 г"
    private mutating func shareAmount() {
        guard var k = foods.indices.last, let a = foods[k].amount, a.isEach else { return }
        while k > 0, foods[k].isJoined, foods[k - 1].amount == nil { k -= 1; foods[k].amount = a }
    }

    // MARK: Meals

    /// "на завтрак творог, на обед суп" names the meal before the foods, "творог на завтрак, суп на обед" after them. A single one is for all.
    private mutating func setMeals() {
        let marks = events.compactMap { if case .meal(let m, _) = $0 { m } else { nil } }
        guard let only = marks.first else { return }
        if marks.count == 1 { for k in foods.indices { foods[k].meal = only }; return }
        func food(_ i: Int) -> Int? { if events.indices.contains(i), case .food(let k) = events[i] { k } else { nil } }
        var current: Meal?, waiting: [Int] = [], isLeading: Bool?
        for (i, e) in events.enumerated() {
            switch e {
            case .food(let k):
                if foods[k].meal != nil { continue }
                if isLeading == true { foods[k].meal = current } else { waiting.append(k) }
            case .meal(let m, _):
                // Foods before it in its own sentence and none after it.
                let isTrailing = food(i - 1) != nil && food(i + 1) == nil
                if isLeading == nil { isLeading = !isTrailing && waiting.isEmpty }
                if isLeading == true, isTrailing {
                    var j = i - 1
                    while let k = food(j) { foods[k].meal = m; j -= 1 }
                } else if isLeading == false {
                    for k in waiting { foods[k].meal = m }
                    waiting = []
                }
                current = m
            case .stop: break
            }
        }
        for k in waiting { foods[k].meal = current }
    }
}
