import Foundation

/// Turns the lines of a photographed label into values per 100 g (ml): Lithuanian, Russian, English, German and Polish labels, tables and
/// running text. Nothing is guessed: what cannot be read for certain is nil. Kilojoules never pass for calories, nor a serving for 100 g.
public enum LabelParser {
    public static func read(_ lines: [OCRLine]) -> LabelReading {
        var t = LabelTable()
        t.read(rows(joined(lines)))
        return t.reading()
    }

    static func per100(_ v: Nutrients, from grams: Double) -> Nutrients {
        grams == 100 ? v : v.mapKnown { n, x in NutritionMath.round(x * 100 / grams, n) }
    }

    /// Without the values that cannot be.
    static func possible(_ v: Nutrients, _ basis: FoodBasis, _ issues: [LabelReading.Issue]) -> (Nutrients, [LabelReading.Issue]) {
        var issues = issues
        // 100 ml of syrup or honey weigh more than 100 g.
        let most = basis == .g ? 100.0 : 140
        let out = v.mapKnown { n, x in
            if x >= 0, x <= (n == .kcal ? 9 * most + 5 : most) { return x }
            issues.append(.unclear(n))
            return nil
        }
        return (out, unique(issues))
    }
    static func unique(_ issues: [LabelReading.Issue]) -> [LabelReading.Issue] {
        var seen = Set<LabelReading.Issue>()
        return issues.filter { seen.insert($0).inserted }
    }

    // MARK: Lines to rows

    /// "Kohlen-" + "hydrate": a word cut at the end of a line is put together.
    private static func joined(_ lines: [OCRLine]) -> [OCRLine] {
        var l = lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && $0.box.height > 0 }
        for i in l.indices {
            let text = l[i].text.trimmingCharacters(in: .whitespaces)
            guard text.count > 3, text.hasSuffix("-"), text.dropLast().last?.isLetter == true else { continue }
            let below = l.indices.filter { k in
                let gap = l[k].box.midY - l[i].box.midY
                return k != i && gap > 0.5 * l[i].box.height && gap < 2 * l[i].box.height && abs(l[k].box.minX - l[i].box.minX) < 0.06 && l[k].text.first?.isLowercase == true
            }.min { l[$0].box.midY < l[$1].box.midY }
            guard let k = below else { continue }
            let rest = l[k].text.prefix { !$0.isWhitespace }
            l[i].text = String(text.dropLast()) + String(rest)
            l[k].text = String(l[k].text.dropFirst(rest.count))
        }
        return l.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Lines of one height are a row, read from left to right. A slightly turned photo is straightened first.
    private static func rows(_ lines: [OCRLine]) -> [[LabelToken]] {
        func group(_ slope: Double) -> [[OCRLine]] {
            func height(_ l: OCRLine) -> Double { l.box.midY - slope * l.box.midX }
            var rows: [(y: Double, h: Double, lines: [OCRLine])] = []
            for l in lines.sorted(by: { height($0) < height($1) }) {
                let y = height(l)
                if let k = rows.indices.last, abs(y - rows[k].y) < 0.5 * min(rows[k].h, l.box.height) {
                    rows[k].lines.append(l)
                    rows[k].y += (y - rows[k].y) / Double(rows[k].lines.count)
                    rows[k].h = max(rows[k].h, l.box.height)
                } else { rows.append((y, l.box.height, [l])) }
            }
            return rows.map { $0.lines.sorted { $0.box.minX < $1.box.minX } }
        }
        var best = group(0)
        for k in 1...10 {
            for slope in [Double(k) * 0.01, Double(k) * -0.01] {
                let g = group(slope)
                // Fewer rows: more of them have met. Lines that lie over each other cannot be in one row.
                if g.count < best.count, g.allSatisfy({ r in zip(r, r.dropFirst()).allSatisfy { $0.box.maxX < $1.box.minX + 0.02 } }) { best = g }
            }
        }
        return best.map { $0.flatMap(LabelText.tokens) }
    }
}

/// What the rows say, before it is decided what it means.
private struct LabelTable {
    typealias Number = LabelToken.Number
    struct Cell { var n: Number; var x: Double }
    /// "100 g", "porcija (30 g)", "%": what a column is for.
    struct Header {
        enum Kind: Equatable { case hundred(FoodBasis), serving(Double?, FoodBasis?), percent }
        var kind: Kind
        var x: Double
    }
    struct Entry {
        var kind: LabelWords.Kind
        var cells: [Cell] = []
        /// "Жиры, г": the unit stands with the name. For the energy "kJ/kcal" in their order.
        var units: [LabelToken.Unit] = []
        var header: Int
    }

    private var entries: [Entry] = []
    private var headers: [[Header]] = [[]]
    private var issues: [LabelReading.Issue] = []

    // MARK: Reading

    mutating func read(_ rows: [[LabelToken]]) {
        var current: Entry?
        var distance = 0, modifierDistance = 99
        var isHeaderOpen = false
        func isPer100(_ n: Number) -> Bool { n.value == 100 && (n.unit == .g || n.unit == .ml) }
        for row in rows {
            let hasHundred = row.contains { $0.number.map(isPer100) ?? false }
            let servingWord = row.first { $0.word.map(LabelWords.isServing) ?? false }
            let isHeaderRow = (hasHundred || servingWord != nil) && !row.contains { $0.number.map { $0.unit == .kcal || $0.unit == .kJ } ?? false }
            distance += 1 // A new row is a step away from the name.
            for (i, token) in row.enumerated() {
                switch token.kind {
                case .stop:
                    if let c = current, c.cells.isEmpty { distance = 99 }
                case .word(let w):
                    if let u = LabelText.unit(w) {
                        if current != nil, current!.cells.isEmpty { current!.units.append(u) }
                        // "kcal" alone behind a number that lost it: "295 |kcal".
                        else if u == .kcal || u == .kJ, let last = current?.cells.indices.last, current!.kind == .energy, current!.cells[last].n.unit == nil { current!.cells[last].n.unit = u }
                        continue
                    }
                    if isHeaderRow, LabelWords.percentHeaders.contains(w) { addHeader(.percent, token.x, &isHeaderOpen); continue }
                    if LabelWords.isServing(w) {
                        if isHeaderRow || current == nil || current?.cells.isEmpty == false {
                            if current?.cells.isEmpty == false { close(&current) }
                            addHeader(.serving(nil, nil), token.x, &isHeaderOpen)
                        }
                        continue
                    }
                    guard let k = LabelWords.kind(w) else { distance += 1; modifierDistance += 1; continue }
                    if var c = current, c.cells.isEmpty {
                        // Still the same name: "iš kurių sočiųjų riebalų rūgščių", "kwasy tłuszczowe nasycone", "Fat / Жиры / Riebalai".
                        let isModified = (c.kind == .nutrient(.saturatedFat) && k == .nutrient(.fat))
                            || (c.kind == .other && (k == .nutrient(.fat) || k == .nutrient(.sugars)))
                            || (c.kind == .totalCarbs && k == .nutrient(.carbs))
                        if !(isModified && modifierDistance <= 4) {
                            if c.kind != k { c.units = [] }
                            c.kind = k
                        }
                        current = c
                    } else {
                        close(&current)
                        current = Entry(kind: k, header: headers.count - 1)
                    }
                    if k == .nutrient(.carbs), i > 0, row[i - 1].word == "total" { current!.kind = .totalCarbs }
                    distance = 0; modifierDistance = 0
                case .number(let n):
                    if n.unit == .other { continue }
                    if n.unit == .g || n.unit == .ml, row[..<i].suffix(3).reversed().prefix(while: { $0.word != nil }).contains(where: { LabelWords.isNetWeight($0.word ?? "") }) { continue }
                    let isEnergy = n.unit == .kcal || n.unit == .kJ
                    let isWeight = n.unit == .g || n.unit == .ml
                    // "100 g" is a header, unless a table that already has one says "Riebalai 100 g".
                    if isPer100(n) {
                        let isValue = current.map { $0.kind != .energy && distance <= 2 && (!$0.cells.isEmpty || !headers[headers.count - 1].isEmpty) } ?? false
                        if !isValue || isHeaderRow && servingWord != nil { close(&current); addHeader(.hundred(n.unit == .ml ? .ml : .g), token.x, &isHeaderOpen); continue }
                    } else if isWeight, isHeaderRow, servingWord != nil || current == nil || current!.kind == .energy {
                        // "porcija (30 g)", "| 100 g | 30 g |"
                        let isNamed = servingWord != nil && (current == nil || current!.cells.isEmpty || current!.kind == .energy)
                        if isNamed || hasHundred { close(&current); addHeader(.serving(n.value, n.unit == .ml ? .ml : .g), token.x, &isHeaderOpen); continue }
                    } else if isWeight, isHeaderOpen, current == nil, case .serving(nil, _)? = headers[headers.count - 1].last?.kind {
                        // The weight of the serving one line below.
                        addHeader(.serving(n.value, n.unit == .ml ? .ml : .g), token.x, &isHeaderOpen); continue
                    }
                    if n.unit == .percent { continue }
                    if isEnergy, current?.kind != .energy {
                        // "8400 kJ / 2000 kcal" is an adult's day, not the food.
                        close(&current)
                        current = Entry(kind: .energy, header: headers.count - 1)
                        distance = 0
                    }
                    guard current != nil, distance <= 4 || isEnergy else { continue }
                    isHeaderOpen = false
                    if current!.cells.isEmpty { current!.header = headers.count - 1 }
                    current!.cells.append(Cell(n: n, x: token.x))
                }
            }
            // A row of a table ends here; a name without its number may go on in the next line.
            if let c = current, !c.cells.isEmpty, c.kind != .energy { close(&current) }
        }
        close(&current)
    }
    private mutating func close(_ e: inout Entry?) {
        if let c = e, !c.cells.isEmpty { entries.append(c) }
        e = nil
    }
    private mutating func addHeader(_ k: Header.Kind, _ x: Double, _ isOpen: inout Bool) {
        if !isOpen { headers.append([]); isOpen = true }
        let g = headers.count - 1
        if case .serving(let grams, let basis) = k {
            // "1 porcija" and its "(30 g)" are one header, wherever the weight stands.
            let near = headers[g].indices.filter { if case .serving(let other, _) = headers[g][$0].kind { (other == nil) != (grams == nil) } else { false } }
                .min { abs(headers[g][$0].x - x) < abs(headers[g][$1].x - x) }
            if let i = near {
                if grams != nil { headers[g][i].kind = .serving(grams, basis) }
                return
            }
            if grams == nil, headers[g].contains(where: { if case .serving = $0.kind { true } else { false } }) { return }
        }
        if headers[g].contains(where: { $0.kind == k && abs($0.x - x) < 0.03 }) { return }
        // The same title in several languages: "Maistinė vertė 100 g / Nutrition per 100 g".
        if case .hundred = k, headers[g].contains(where: { if case .hundred = $0.kind { true } else { false } }) { return }
        headers[g].append(Header(kind: k, x: x))
    }

    // MARK: Deciding

    private enum Column: Hashable { case hundred, serving, unknown(Int) }
    private struct Value { var v: Double; var isBound: Bool }

    mutating func reading() -> LabelReading {
        guard entries.contains(where: { $0.kind != .other }) else { return LabelReading(issues: [.noTable]) }
        var found: [Column: [Nutrient: [Value]]] = [:], unclear = Set<Nutrient>()
        var kcal: [Column: [Double]] = [:], kJ: [Column: [Double]] = [:], bare: [Column: [Double]] = [:]
        var basis: FoodBasis?, servingBasis: FoodBasis?, grams: Double?
        var sodium: [Column: [Value]] = [:], totalCarbs = Set<Column>()

        for h in headers.flatMap({ $0 }) {
            switch h.kind {
            case .hundred(let b): basis = basis ?? b
            case .serving(let g?, let b): if g > 0, g <= 2000 { grams = grams ?? g; servingBasis = servingBasis ?? b }
            default: break
            }
        }
        // A title under the table: "Values per 100 g".
        if headers.count == 2, entries.allSatisfy({ $0.header == 0 }) { for i in entries.indices { entries[i].header = 1 } }
        let groups = Dictionary(grouping: entries, by: \.header).sorted { $0.key < $1.key }
        for (h, all) in groups {
            let rows = all.filter { $0.kind != .energy }.map { $0.cells.map(\.x) }
            let energy = all.filter { $0.kind == .energy }.flatMap { e in
                Dictionary(grouping: Self.split(e), by: \.n.unit).filter { $0.key != nil }.map { $0.value.map(\.x) }
            }
            let columns = Columns(rows, energy, headers[h])
            for e in all {
                if e.kind == .energy {
                    let split = Self.split(e), units: [LabelToken.Unit?] = [.kcal, .kJ, nil]
                    for u in units {
                        let cells = split.filter { $0.n.unit == u }
                        for (i, c) in cells.enumerated() {
                            guard let col = columns.column(i, of: cells.count, c.x) else { continue }
                            if c.n.isUnclear { if u != .kJ { unclear.insert(.kcal) }; continue }
                            switch u { case .kcal: kcal[col, default: []].append(c.n.value); case .kJ: kJ[col, default: []].append(c.n.value); default: bare[col, default: []].append(c.n.value) }
                        }
                    }
                    continue
                }
                guard e.kind != .other else { continue }
                let n: Nutrient = switch e.kind { case .nutrient(let n): n; case .sodium: .salt; default: .carbs }
                for (i, c) in e.cells.enumerated() {
                    guard let col = columns.column(i, of: e.cells.count, c.x) else { continue }
                    guard let v = grams100(c.n, e.units, all) else { unclear.insert(n); continue }
                    let value = Value(v: e.kind == .sodium ? NutritionMath.round(v * 2.5, digits: 3) : v, isBound: c.n.isBound)
                    if e.kind == .sodium { sodium[col, default: []].append(value) } else { found[col, default: [:]][n, default: []].append(value) }
                    if e.kind == .totalCarbs { totalCarbs.insert(col) }
                }
            }
        }

        /// One value for every nutrient of a column. The same table in two languages says everything twice; when it disagrees, nothing is certain.
        func table(_ col: Column) -> (Nutrients, Set<Nutrient>) {
            var v = Nutrients(), bounds = Set<Nutrient>()
            for n in Nutrient.allCases where n != .kcal {
                guard let all = found[col]?[n], let first = all.first else { continue }
                guard all.allSatisfy({ abs($0.v - first.v) < 0.001 }) else { unclear.insert(n); continue }
                v[n] = first.v
                if first.isBound { bounds.insert(n) }
            }
            if v.salt == nil, found[col]?[.salt] == nil, let s = sodium[col]?.first {
                v.salt = s.v
                if s.isBound { bounds.insert(.salt) }
                issues.append(.saltFromSodium)
            }
            if totalCarbs.contains(col), let c = v.carbs { v.carbs = v.fiber.map { max(0, c - $0) }; if v.carbs == nil { unclear.insert(.carbs) } }
            v.kcal = energy(kcal[col] ?? [], kJ[col] ?? [], bare[col] ?? [], v, &unclear)
            return (v, bounds)
        }

        var r = LabelReading(servingGrams: grams == 100 ? nil : grams)
        var (hundred, bounds) = table(.hundred)
        var (serving, servingBounds) = table(.serving)
        if let g = grams, g != 100, !hundred.isEmpty, !serving.isEmpty { compare(&hundred, &serving, &bounds, &servingBounds, g / 100, &unclear) }

        if !hundred.isEmpty {
            r.per100 = hundred; r.upperBounds = bounds; r.basis = basis ?? .g
        } else if !serving.isEmpty {
            if let g = grams {
                r.per100 = LabelParser.per100(serving, from: g); r.upperBounds = servingBounds; r.basis = servingBasis ?? basis ?? .g
                if g != 100 { issues.append(.convertedFromServing(g)) }
            } else { r.printed = serving; r.upperBounds = servingBounds; issues.append(.servingWeightUnknown) }
        } else {
            let (v, b) = table(.unknown(0))
            // Two columns and no word about either: nobody knows which is which.
            if found[.unknown(1)] == nil, kcal[.unknown(1)] == nil { r.printed = v; r.upperBounds = b }
            else { for n in Nutrient.allCases where found[.unknown(0)]?[n] != nil || (n == .kcal && v.kcal != nil) { unclear.insert(n) } }
            issues.append(.basisUnknown)
        }
        (r.per100, issues) = LabelParser.possible(r.per100, r.basis ?? .g, issues)
        issues += Nutrient.allCases.filter { unclear.contains($0) && r.per100[$0] == nil && r.printed[$0] == nil }.map { .unclear($0) }
        r.upperBounds = r.upperBounds.filter { r.per100[$0] != nil || r.printed[$0] != nil }
        r.issues = LabelParser.unique(issues)
        return r
    }

    /// A value in grams. nil: not certain.
    private func grams100(_ n: Number, _ units: [LabelToken.Unit], _ all: [Entry]) -> Double? {
        if n.isUnclear { return nil }
        let unit = n.unit ?? units.first
        switch unit {
        case .mg: return n.value / 1000
        case .g: return n.value
        case nil:
            // The camera reads "3,5g" as "3,59". Where the others have their "g", a 9 at the end without one is no digit to trust.
            let cells = all.filter { $0.kind != .energy && $0.units.isEmpty }.flatMap(\.cells)
            let withUnit = cells.filter { $0.n.unit == .g || $0.n.unit == .mg }.count
            return n.text.hasSuffix("9") && n.text.count > 1 && withUnit * 2 >= cells.count ? nil : n.value
        default: return nil
        }
    }

    // MARK: Energy

    /// The numbers of an energy row by unit. "1 234" in two pieces is put together, bare numbers take the units of the name in their order.
    private static func split(_ e: Entry) -> [Cell] {
        var out: [Cell] = []
        for c in e.cells where c.n.unit == nil || c.n.unit == .kcal || c.n.unit == .kJ {
            let isThousand = out.last.map { $0.n.unit == nil && $0.n.text.count == 1 && $0.n.value >= 1 } ?? false
            if isThousand, let last = out.last, c.n.isGlued, c.n.text.count == 3, c.n.text.allSatisfy(\.isNumber) {
                out[out.count - 1].n.value = last.n.value * 1000 + c.n.value
                out[out.count - 1].n.unit = c.n.unit
                out[out.count - 1].x = (last.x + c.x) / 2
            } else { out.append(c) }
        }
        let units = e.units.filter { $0 == .kcal || $0 == .kJ }
        let bare = out.indices.filter { out[$0].n.unit == nil }
        if !bare.isEmpty, bare.count == out.count {
            if Set(units).count == 1 { for i in bare { out[i].n.unit = units[0] } }
            else if units.count >= 2, bare.count.isMultiple(of: 2) { for (k, i) in bare.enumerated() { out[i].n.unit = units[k % 2] } }
            else if bare.count.isMultiple(of: 2) {
                // "1234 / 295": only kJ and kcal stand in this ratio.
                let pairs = stride(from: 0, to: bare.count, by: 2).map { (bare[$0], bare[$0 + 1]) }
                if pairs.allSatisfy({ isSame(kcal: out[$0.1].n.value, kJ: out[$0.0].n.value) }) { for p in pairs { out[p.0].n.unit = .kJ; out[p.1].n.unit = .kcal } }
                else if pairs.allSatisfy({ isSame(kcal: out[$0.0].n.value, kJ: out[$0.1].n.value) }) { for p in pairs { out[p.0].n.unit = .kcal; out[p.1].n.unit = .kJ } }
            }
        }
        return out
    }
    private static func isSame(kcal: Double, kJ: Double) -> Bool { abs(kJ - kcal * 4.184) <= max(6, 0.03 * kJ) }

    /// The calories of one column. Kilojoules only check them, or give them when there are none.
    private mutating func energy(_ kcal: [Double], _ kJ: [Double], _ bare: [Double], _ v: Nutrients, _ unclear: inout Set<Nutrient>) -> Double? {
        func isReference(_ x: Double, _ day: Double) -> Bool { x == day }
        let c = kcal.filter { !isReference($0, 2000) }, j = kJ.filter { !isReference($0, 8400) && !isReference($0, 8360) && !isReference($0, 8374) }
        /// What protein, fat and carbs give, fits or does not.
        func fits(_ x: Double) -> Bool? {
            guard let p = v.protein, let f = v.fat, let h = v.carbs else { return nil }
            let sum = 4 * p + 9 * f + 4 * h + 2 * (v.fiber ?? 0)
            return abs(x - sum) <= max(12, 0.15 * max(x, sum))
        }
        func doubt() -> Double? { unclear.insert(.kcal); return nil }
        guard Set(c).count <= 1, Set(j).count <= 1 else {
            // Two readings of one number: the pair that belongs together wins.
            let pairs = Set(c).filter { x in j.contains { Self.isSame(kcal: x, kJ: $0) } }
            return pairs.count == 1 ? pairs.first : doubt()
        }
        if let x = c.first {
            guard let y = j.first else {
                // A kilojoule number with "kcal" behind it.
                return fits(x) == false && fits(x / 4.184) == true ? doubt() : x
            }
            if Self.isSame(kcal: x, kJ: y) { return x }
            if Self.isSame(kcal: y, kJ: x) { return y } // the units have changed places
            return fits(x) == true && fits(y / 4.184) != true ? x : doubt()
        }
        if let y = j.first {
            issues.append(.energyFromKilojoules)
            return NutritionMath.round(y / 4.184)
        }
        // A number without a unit: only the other nutrients can tell which it is.
        guard let x = bare.first, Set(bare).count == 1 else { return bare.isEmpty ? nil : doubt() }
        switch (fits(x), fits(x / 4.184)) {
        case (true?, false?): return x
        case (false?, true?): issues.append(.energyFromKilojoules); return NutritionMath.round(x / 4.184)
        default: return doubt()
        }
    }

    // MARK: Two columns against each other

    /// `k`: how much of 100 g a serving is. Headers that slipped to the wrong column are noticed by the numbers; so is a misread one.
    private func compare(_ a: inout Nutrients, _ b: inout Nutrients, _ aBounds: inout Set<Nutrient>, _ bBounds: inout Set<Nutrient>, _ k: Double, _ unclear: inout Set<Nutrient>) {
        let both = Nutrient.allCases.filter { a[$0] != nil && b[$0] != nil && !aBounds.contains($0) && !bBounds.contains($0) }
        func fits(_ whole: Double, _ part: Double, _ n: Nutrient) -> Bool {
            let expected = whole * k, off = abs(part - expected)
            let allowed: Double = (n == .kcal ? 2 : 0.11) + 0.08 * max(part, expected)
            return off <= allowed || (part == part.rounded() && off <= 0.5)
        }
        let right = both.filter { fits(a[$0]!, b[$0]!, $0) }, swapped = both.filter { fits(b[$0]!, a[$0]!, $0) }
        if swapped.count >= 2, swapped.count > 2 * right.count { swap(&a, &b); swap(&aBounds, &bBounds); return compareOnce(&a, b, both, swapped, &unclear) }
        if right.count >= 2 { return compareOnce(&a, b, both, right, &unclear) }
        // The columns have nothing to do with each other: the weight of the serving is misread or they are other columns. The "100 g" one stands.
    }
    private func compareOnce(_ a: inout Nutrients, _ b: Nutrients, _ both: [Nutrient], _ good: [Nutrient], _ unclear: inout Set<Nutrient>) {
        guard good.count * 2 > both.count else { return }
        for n in both where !good.contains(n) { a[n] = nil; unclear.insert(n) }
    }

    /// Which number of a row stands in which column.
    private struct Columns {
        private var centers: [Double] = []
        private var kinds: [Column?] = []

        init(_ rows: [[Double]], _ energy: [[Double]], _ headers: [Header]) {
            let weights = headers.filter { $0.kind != .percent }.sorted { $0.x < $1.x }
            let counts = Dictionary(grouping: (rows + energy).map(\.count), by: { $0 }).mapValues(\.count)
            // As many columns as titles, if any row is that long; else the usual number of values. Running text has one behind every name.
            let titled = [headers.count, weights.count].first { $0 > 1 && counts[$0] != nil }
            let n = titled ?? counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? 1
            let full = rows.contains { $0.count == n } ? rows.filter { $0.count == n } : energy.filter { $0.count == n }
            centers = (0..<n).map { i in let x = full.map { $0[i] }.sorted(); return x.isEmpty ? 0.5 : x[x.count / 2] }
            func column(_ h: Header) -> Column? { switch h.kind { case .hundred: .hundred; case .serving: .serving; case .percent: nil } }
            let headers = headers.sorted { $0.x < $1.x }
            // Figures of a column without a header: not known.
            kinds = (0..<n).map { .unknown($0) }
            if n == 0 { return }
            // The numbers of running text stand anywhere, those of a table one under another.
            let firsts = full.map { $0[0] }
            let isText = n == 1 && (firsts.max() ?? 0) - (firsts.min() ?? 0) > 0.25
            if n == 1 {
                if weights.count == 1 { kinds = [column(weights[0])]; return }
                // A title names both, and one column is left: the header above it counts, if it is plainly above it.
                guard !isText, let best = weights.min(by: { abs($0.x - centers[0]) < abs($1.x - centers[0]) }) else {
                    // "100 g (1 porcija 30 g): ..." in running text: the first one named.
                    kinds = [weights.first.flatMap(column) ?? .unknown(0)]
                    if weights.count > 1, !weights.contains(where: { column($0) == .hundred }) { kinds = [.serving] }
                    return
                }
                let others = weights.filter { $0.x != best.x }.map { abs($0.x - centers[0]) }.min() ?? 1
                kinds = [abs(best.x - centers[0]) < 0.12 && others > 2 * abs(best.x - centers[0]) ? column(best) : .unknown(0)]
                return
            }
            if headers.count == n { kinds = headers.map(column); return }
            if weights.count == n { kinds = weights.map(column); return }
            let step = zip(centers, centers.dropFirst()).map { $1 - $0 }.min() ?? 1
            for h in headers {
                guard let i = centers.indices.min(by: { abs(centers[$0] - h.x) < abs(centers[$1] - h.x) }), abs(centers[i] - h.x) < 0.5 * step else { continue }
                kinds[i] = column(h)
            }
        }
        /// nil: a column to leave out.
        func column(_ i: Int, of count: Int, _ x: Double) -> Column? {
            guard !kinds.isEmpty else { return .unknown(i) }
            if count == kinds.count { return kinds[i] }
            if kinds.count == 1 { return i == 0 ? kinds[0] : nil }
            let step = zip(centers, centers.dropFirst()).map { $1 - $0 }.min() ?? 1
            guard let k = centers.indices.min(by: { abs(centers[$0] - x) < abs(centers[$1] - x) }), abs(centers[k] - x) < 0.6 * step else { return .unknown(9) }
            return kinds[k]
        }
    }
}
