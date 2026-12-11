import Foundation
import Testing
@testable import NutriKit

/// Labels as the camera gives them: pieces of text with their places, in no order.
private enum Photo {
    /// A row per line of `text`, "|" between the cells. `x`: where the cells start.
    static func table(_ text: String, x: [Double] = [0.05, 0.55, 0.75, 0.9], slope: Double = 0) -> [OCRLine] {
        var out: [OCRLine] = []
        for (r, row) in text.split(separator: "\n").enumerated() {
            for (c, cell) in row.split(separator: "|", omittingEmptySubsequences: false).enumerated() {
                let t = cell.trimmingCharacters(in: .whitespaces)
                guard !t.isEmpty else { continue }
                let width = Double(t.count) * 0.011
                out.append(OCRLine(text: t, box: CGRect(x: x[c], y: 0.1 + 0.04 * Double(r) + slope * (x[c] + width / 2), width: width, height: 0.03)))
            }
        }
        return out.reversed()
    }
    static func text(_ s: String) -> [OCRLine] { table(s, x: [0.05]) }
}
private func values(_ r: LabelReading) -> [Double?] { let v = r.per100; return [v.kcal, v.protein, v.fat, v.saturatedFat, v.carbs, v.sugars, v.fiber, v.salt] }

@Suite struct LabelTests {
    // MARK: Labels of five countries

    @Test func lithuanianTable() {
        let r = LabelParser.read(Photo.table("""
        Maistinė vertė | 100 g
        Energinė vertė | 2252 kJ / 539 kcal
        Riebalai | 30,9 g
        iš kurių sočiųjų riebalų rūgščių | 10,6 g
        Angliavandeniai | 57,5 g
        iš kurių cukrų | 56,3 g
        Baltymai | 6,3 g
        Druska | 0,107 g
        """))
        #expect(values(r) == [539, 6.3, 30.9, 10.6, 57.5, 56.3, nil, 0.107])
        #expect(r.basis == .g && r.issues.isEmpty && r.warnings.isEmpty && r.missing.isEmpty && r.servingGrams == nil)
        let d = r.draft(barcode: " 4770 0000 00016 ", language: .lt)
        #expect(d.per100 == r.per100 && d.barcode == "4770000000016" && d.portions.isEmpty && !d.isEstimated)
    }

    /// Without its marks, as a camera that does not know Lithuanian reads it, and with a letter wrong.
    @Test func lithuanianTextWithoutMarks() {
        let r = LabelParser.read(Photo.text("""
        Sudetis: pienas, cukrus 8 %, vysnios 12 %, krakmolas, druska. Grynasis kiekis 150 g.
        100 g produkto maistine verte: energine verte 397 kJ/
        94 kcal, riebalai 2,8 g, is kuriu sociuju riebalu
        rugsciu 1,9 g, angllavandeniai 13,2 g, is kuriu cukru
        12,9 g, baltymai 3,6 g, druska 0,12 g.
        Laikyti nuo 2 iki 6 °C. Tinka vartoti iki 2026 12 24.
        """))
        #expect(values(r) == [94, 3.6, 2.8, 1.9, 13.2, 12.9, nil, 0.12])
        #expect(r.basis == .g && r.issues.isEmpty)
    }

    @Test func russianText() {
        let r = LabelParser.read(Photo.text("""
        Творог 5 %. Состав: молоко нормализованное, закваска.
        Пищевая ценность в 100 г продукта: белки - 16,0 г,
        жиры - 5,0 г, углеводы - 3,0 г. Энергетическая
        ценность (калорийность) - 506 кДж / 121 ккал.
        Масса нетто 180 г. Хранить при температуре 4±2 °С.
        """))
        #expect(values(r) == [121, 16, 5, nil, 3, nil, nil, nil] && r.basis == .g && r.issues.isEmpty)
    }

    @Test func russianTableWithUnitsInTheNames() {
        let r = LabelParser.read(Photo.table("""
        Пищевая ценность | на 100 мл
        Жиры, г | 3,2
        в том числе насыщенные, г | 2
        Углеводы, г | 4,7
        в том числе сахара, г | 4,7
        Белки, г | 2,9
        Соль, г | 0,1
        Энергетическая ценность, ккал | 59
        """))
        #expect(values(r) == [59, 2.9, 3.2, 2, 4.7, 4.7, nil, 0.1] && r.basis == .ml && r.issues.isEmpty)
    }

    @Test func englishTableWithServingAndPercent() {
        let r = LabelParser.read(Photo.table("""
        Nutrition | per 100g | per 40g serving | %RI*
        Energy | 1567kJ | 627kJ |
        | 373kcal | 149kcal | 7%
        Fat | 6.5g | 2.6g | 4%
        of which saturates | 1.2g | 0.5g | 3%
        of which monounsaturates | 2.4g | 1.0g |
        Carbohydrate | 60g | 24g | 9%
        of which sugars | 1.1g | 0.4g | <1%
        Fibre | 9.0g | 3.6g |
        Protein | 11g | 4.4g | 9%
        Salt | <0.01g | <0.01g | <1%
        *Reference intake of an average adult (8400kJ/2000kcal)
        """))
        #expect(values(r) == [373, 11, 6.5, 1.2, 60, 1.1, 9, 0.01])
        #expect(r.upperBounds == [.salt] && r.servingGrams == 40 && r.basis == .g && r.issues.isEmpty)
        #expect(r.draft(language: .ru).portions == [FoodPortion(name: "порция", grams: 40)])
    }

    @Test func germanTable() {
        let r = LabelParser.read(Photo.table("""
        Durchschnittliche Nährwerte | pro 100 g | pro Portion
        | | (30 g)
        Brennwert | 1.602 kJ / | 481 kJ /
        | 380 kcal | 114 kcal
        Fett, davon | 3,4 g | 1,0 g
        gesättigte Fettsäuren | 0,6 g | 0,2 g
        Kohlenhydrate, davon | 74 g | 22 g
        Zucker | 24 g | 7,2 g
        Ballaststoffe | 5,5 g | 1,7 g
        Eiweiß | 10 g | 3,0 g
        Salz | 0,83 g | 0,25 g
        """))
        #expect(values(r) == [380, 10, 3.4, 0.6, 74, 24, 5.5, 0.83] && r.servingGrams == 30 && r.issues.isEmpty)
    }

    @Test func polishTable() {
        let r = LabelParser.read(Photo.table("""
        Wartość odżywcza | w 100 g | w porcji (25 g)
        Wartość energetyczna | 2 185 kJ / 525 kcal | 546 kJ / 131 kcal
        Tłuszcz | 31 g | 7,8 g
        w tym kwasy tłuszczowe nasycone | 2,5 g | 0,6 g
        Węglowodany | 53 g | 13 g
        w tym cukry | 1,9 g | 0,5 g
        Błonnik | 4,4 g | 1,1 g
        Białko | 6,1 g | 1,5 g
        Sól | 1,3 g | 0,33 g
        """))
        #expect(values(r) == [525, 6.1, 31, 2.5, 53, 1.9, 4.4, 1.3] && r.servingGrams == 25 && r.issues.isEmpty)
    }

    /// One table in three languages, as on packs for the Baltic countries: every name is a translation of the same.
    @Test func threeLanguagesInOneTable() {
        let r = LabelParser.read(Photo.table("""
        Maistinė vertė / Uzturvērtība / Toitumisalane teave | 100 g
        Energinė vertė / Enerģētiskā vērtība / Energiasisaldus | 1042 kJ / 250 kcal
        Riebalai / Tauki / Rasvad | 18 g
        iš kurių sočiosios / piesātinātās / küllastunud | 11 g
        Angliavandeniai / Ogļhidrāti / Süsivesikud | 2,0 g
        iš kurių cukrūs / cukuri / suhkrud | 2,0 g
        Baltymai / Olbaltumvielas / Valgud | 20 g
        Druska / Sāls / Sool | 1,4 g
        """))
        #expect(values(r) == [250, 20, 18, 11, 2, 2, nil, 1.4] && r.issues.isEmpty)
    }

    /// The same table printed twice: it agrees with itself, but the unread number is not lost.
    @Test func theSameInTwoLanguages() {
        let r = LabelParser.read(Photo.text("""
        LT Maistinė vertė 100 ml: energinė vertė 180 kJ / 42 kcal, riebalai 0 g,
        angliavandeniai 10,6 g, iš kurių cukrų 10,6 g, baltymai 0 g, druska 0 g.
        EN Nutrition per 100 ml: energy 180 kJ / 42 kcal, fat 0 g,
        carbohydrate 10,6 g, of which sugars 10,6 g, protein 0 g, salt 0 g.
        """))
        #expect(values(r) == [42, 0, 0, nil, 10.6, 10.6, nil, 0] && r.basis == .ml && r.issues.isEmpty)
    }

    // MARK: Per serving is not per 100 g

    @Test func onlyPerServing() {
        let r = LabelParser.read(Photo.table("""
        Пищевая ценность | на порцию 30 г
        Энергетическая ценность | 120 ккал
        Белки | 3 г
        Жиры | 6 г
        Углеводы | 13,5 г
        """))
        #expect(values(r) == [400, 10, 20, nil, 45, nil, nil, nil])
        #expect(r.issues == [.convertedFromServing(30)] && r.servingGrams == 30)
    }

    @Test func aServingWithoutAWeight() {
        let r = LabelParser.read(Photo.table("""
        Nutrition facts | per serving
        Energy | 210 kcal
        Fat | 9 g
        Carbohydrate | 25 g
        Protein | 7 g
        """))
        #expect(r.per100.isEmpty && r.basis == nil && r.issues == [.servingWeightUnknown] && r.printed.kcal == 210)
        let known = r.printed(for: 50)
        #expect(known.per100 == Nutrients(kcal: 420, protein: 14, fat: 18, carbs: 50) && known.printed.isEmpty && known.issues == [.convertedFromServing(50)] && known.servingGrams == 50)
    }

    @Test func nobodySaysPerWhat() {
        let r = LabelParser.read(Photo.table("""
        Energinė vertė | 1234 kJ / 295 kcal
        Riebalai | 12 g
        Angliavandeniai | 30 g
        Baltymai | 16 g
        """))
        #expect(r.per100.isEmpty && r.basis == nil && r.issues == [.basisUnknown] && r.printed.fat == 12)
        #expect(r.printed(for: 100).per100.kcal == 295 && r.printed(for: 100).issues.isEmpty)
        #expect(r.draft().per100.isEmpty, "the form stays empty until the person has said it")

        // Two columns without titles are even less clear: nothing to ask about either.
        let two = LabelParser.read(Photo.table("""
        Energinė vertė | 295 kcal | 89 kcal
        Riebalai | 12 g | 3,6 g
        Baltymai | 16 g | 4,8 g
        """))
        #expect(two.per100.isEmpty && two.printed.isEmpty && two.issues.contains(.basisUnknown) && two.issues.contains(.unclear(.fat)))
    }

    /// The titles have slipped: the numbers show which column is the whole.
    @Test func swappedColumns() {
        let r = LabelParser.read(Photo.table("""
        Nutrition | per 25 g serving | per 100 g
        Energy | 2000 kJ / 478 kcal | 500 kJ / 120 kcal
        Fat | 20 g | 5 g
        Carbohydrate | 64,4 g | 16,1 g
        Protein | 10 g | 2,5 g
        """))
        #expect(values(r) == [478, 10, 20, nil, 64.4, nil, nil, nil])
    }
    /// The serving stands first and the titles are right.
    @Test func servingColumnFirst() {
        let r = LabelParser.read(Photo.table("""
        Пищевая ценность | 1 порция (50 г) | 100 г
        Калорийность | 180 ккал | 360 ккал
        Белки | 6 г | 12 г
        Жиры | 2 г | 4 г
        Углеводы | 34,5 г | 69 г
        """))
        #expect(values(r) == [360, 12, 4, nil, 69, nil, nil, nil] && r.servingGrams == 50 && r.issues.isEmpty)
    }
    /// The two columns check each other: a lost decimal point shows.
    @Test func aMisreadNumberInOneColumn() {
        let r = LabelParser.read(Photo.table("""
        Nutrition | 100 g | 50 g portion
        Energy | 400 kcal | 200 kcal
        Fat | 82 g | 4,1 g
        Carbohydrate | 70 g | 35 g
        Protein | 10 g | 5 g
        """))
        #expect(r.per100.fat == nil && r.issues == [.unclear(.fat)] && r.per100.protein == 10 && r.per100.kcal == 400)
    }

    /// An empty cell does not move the others: "Fat 3 g" is the serving's, "Carbohydrate 65 g" the whole's.
    @Test func emptyCells() {
        let r = LabelParser.read(Photo.table("""
        Nutrition | 100 g | 30 g serving
        Energy | 400 kcal | 120 kcal
        Fat | | 3 g
        Carbohydrate | 65 g |
        Protein | 12 g | 3,6 g
        """))
        #expect(values(r) == [400, 12, nil, nil, 65, nil, nil, nil] && r.missing == [.fat])
    }
    /// Vision often gives a whole row in one piece, or puts the list of ingredients on the same height.
    @Test func rowsInOnePiece() {
        let r = LabelParser.read(Photo.text("""
        Maistinė vertė 100 g 30 g porcijoje
        Energinė vertė 1674 kJ / 400 kcal 502 kJ / 120 kcal
        Riebalai 10 g 3 g
        Angliavandeniai 65 g 19,5 g
        Baltymai 12 g 3,6 g
        """))
        #expect(r.per100 == Nutrients(kcal: 400, protein: 12, fat: 10, carbs: 65) && r.servingGrams == 30)

        let beside = LabelParser.read(Photo.table("""
        Sudėtis: kvietiniai miltai, cukrus, | Maistinė vertė 100 g
        riebalai (palmių), druska 1 %, | Energinė vertė 1674 kJ / 400 kcal
        kakavos milteliai 3,2 %, baltymai | Riebalai 10 g
        pieno milteliai, druska, kiaušiniai | Angliavandeniai 65 g
        Grynasis kiekis 250 g | Baltymai 12 g
        """))
        #expect(beside.per100 == Nutrients(kcal: 400, protein: 12, fat: 10, carbs: 65) && beside.servingGrams == nil)
    }
    /// The number between the two lines of its name, a name cut by a hyphen, a share of the day without its sign, a weight of the pack.
    @Test func awkwardLayouts() {
        var lines = Photo.table("""
        Nährwerte | 100 g | % RMV
        Energie | 400 kcal | 20
        Kohlen- | 65 g | 25
        hydrate
        Fett | 10 g | 14
        """)
        #expect(LabelParser.read(lines).per100 == Nutrients(kcal: 400, fat: 10, carbs: 65))

        lines = Photo.table("Grynasis kiekis 200 g | Maistinė vertė 100 g\n| Energinė vertė 400 kcal\nRiebalai, iš kurių sočiųjų |\nriebalų rūgščių |")
        lines.append(OCRLine(text: "4 g", box: CGRect(x: 0.55, y: 0.2, width: 0.05, height: 0.03)))
        let r = LabelParser.read(lines)
        #expect(r.per100 == Nutrients(kcal: 400, saturatedFat: 4) && r.servingGrams == nil && r.missing == [.protein, .fat, .carbs])

        // The weight of the pack is no "per 100 g".
        let net = LabelParser.read(Photo.text("Масса нетто 100 г\nБелки 12 г, жиры 10 г, углеводы 65 г, 400 ккал"))
        #expect(net.per100.isEmpty && net.issues == [.basisUnknown] && net.printed.kcal == 400)
    }
    @Test func twoTextsForTwoWeights() {
        let r = LabelParser.read(Photo.text("""
        Пищевая ценность 100 г: белки 12 г, жиры 10 г, углеводы 65 г, 400 ккал.
        Пищевая ценность 1 порции (30 г): белки 3,6 г, жиры 3 г, углеводы 19,5 г, 120 ккал.
        """))
        #expect(r.per100 == Nutrients(kcal: 400, protein: 12, fat: 10, carbs: 65) && r.servingGrams == 30 && r.issues.isEmpty)
        let oil = LabelParser.read(Photo.text("100 g produkto: energinė vertė 3700 kJ / 900 kcal, riebalai 100 g, iš kurių sočiųjų riebalų rūgščių 11 g, baltymai 0 g"))
        #expect(oil.per100 == Nutrients(kcal: 900, protein: 0, fat: 100, saturatedFat: 11), "100 g of fat is a value")
    }

    // MARK: Kilojoules are not calories

    @Test func kilojoulesOnly() {
        let r = LabelParser.read(Photo.table("""
        Nährwerte | 100 g
        Energie | 1548 kJ
        Fett | 10 g
        Kohlenhydrate | 50 g
        Eiweiß | 20 g
        """))
        #expect(r.per100.kcal == 370 && r.issues == [.energyFromKilojoules])
    }
    @Test func energyWithoutUnits() {
        func energy(_ cell: String, name: String = "Energy", macros: Bool = true) -> LabelReading {
            LabelParser.read(Photo.table("Nutrition | 100 g\n\(name) | \(cell)\n" + (macros ? "Fat | 10 g\nCarbohydrate | 50 g\nProtein | 20 g" : "Fat | 10 g")))
        }
        #expect(energy("1548 / 370").per100.kcal == 370, "only kJ and kcal stand in this ratio")
        #expect(energy("370 / 1548").per100.kcal == 370)
        #expect(energy("1548 / 370", name: "Energy (kJ/kcal)").per100.kcal == 370)
        #expect(energy("1 548", name: "Energy, kJ").per100.kcal == 370)
        #expect(energy("370").per100.kcal == 370, "the macros say what it is")
        #expect(energy("1548").per100.kcal == 370, "and here too")
        let unknown = energy("370", macros: false)
        #expect(unknown.per100.kcal == nil && unknown.issues == [.unclear(.kcal)], "kJ or kcal: nobody can tell")
        #expect(energy("1548 kcal / 370 kJ").per100.kcal == 370, "the units have changed places")
        #expect(energy("1548 kJ / 870 kcal").per100.kcal == nil, "they contradict each other")
        #expect(energy("1848 kJ / 370 kcal").per100.kcal == 370, "the macros agree with one of them")
        #expect(energy("1548 kcal").per100.kcal == nil, "kilojoules under a wrong name")
        #expect(energy("1.548 kJ / 370 kcal").per100.kcal == 370 && energy("1,548 kJ/370 kcal").per100.kcal == 370)
    }

    // MARK: Not certain is nil

    @Test func doubtfulNumbers() {
        func fat(_ cell: String) -> LabelReading {
            LabelParser.read(Photo.table("Maistinė vertė | 100 g\nEnerginė vertė | 400 kcal\nRiebalai | \(cell)\nAngliavandeniai | 50 g\nBaltymai | 9,5 g\nDruska | 0,5 g"))
        }
        for bad in ["3,59", "129", "1,2-1,8 g", "3.5.2 g", "135 g"] {
            let r = fat(bad)
            #expect(r.per100.fat == nil && r.issues.contains(.unclear(.fat)) && r.per100.carbs == 50, "\(bad)")
        }
        #expect(fat("-").per100.fat == nil && fat("pėdsakai").per100.fat == nil && fat("g").per100.fat == nil)
        #expect(fat("O,5 g").per100.fat == 0.5 && fat("0, 5 g").per100.fat == 0.5 && fat("l,5 g").per100.fat == 1.5 && fat("12q").per100.fat == 12 && fat("0 g").per100.fat == 0)
        #expect(fat("7 %").per100.fat == nil, "a share of the day is not grams")
        #expect(fat("500 mg").per100.fat == 0.5)
    }
    @Test func lessThan() {
        for text in ["<0,5 g", "< 0,5 g", "mažiau kaip 0,5 g", "менее 0,5 г", "less than 0.5 g", "weniger als 0,5 g", "mniej niż 0,5 g"] {
            let r = LabelParser.read(Photo.table("Maistinė vertė | 100 g\nEnerginė vertė | 290 kcal\nRiebalai | \(text)\nAngliavandeniai | 60 g\nBaltymai | 12 g"))
            #expect(r.per100.fat == 0.5 && r.upperBounds == [.fat] && r.issues.isEmpty, "\(text)")
        }
    }
    @Test func saltFromSodium() {
        let r = LabelParser.read(Photo.table("Nutrition | 100 g\nEnergy | 400 kcal\nFat | 8 g\nProtein | 12 g\nSodium | 480 mg"))
        #expect(r.per100.salt == 1.2 && r.issues == [.saltFromSodium])
        // Salt itself is better.
        let both = LabelParser.read(Photo.table("Nutrition | 100 g\nEnergy | 400 kcal\nSalt | 1.25 g\nSodium | 0.5 g"))
        #expect(both.per100.salt == 1.25 && both.issues.isEmpty)
    }
    /// Fats the diary does not keep, starch, polyols and vitamins keep their numbers to themselves.
    @Test func otherNutrientsDoNotLeak() {
        let r = LabelParser.read(Photo.table("""
        Пищевая ценность | 100 г
        Энергия | 1870 кДж / 447 ккал
        Жиры | 20 г
        насыщенные жиры | 3 г
        мононенасыщенные жиры | 11 г
        полиненасыщенные жиры | 6 г
        трансжиры | 0,2 г
        Углеводы | 55 г
        крахмал | 40 г
        многоатомные спирты (полиолы) | 2 г
        Белки | 10 г
        Витамин B12 | 2,5 мкг
        Кальций | 120 мг
        """))
        #expect(values(r) == [447, 10, 20, 3, 55, nil, nil, nil] && r.issues.isEmpty)
    }

    @Test func aTurnedPhoto() {
        for slope in [-0.07, -0.04, 0.04, 0.07] {
            let r = LabelParser.read(Photo.table("""
            Maistinė vertė | 100 g | 30 g porcija
            Energinė vertė | 1674 kJ / 400 kcal | 502 kJ / 120 kcal
            Riebalai | 10 g | 3 g
            Angliavandeniai | 65 g | 19,5 g
            Baltymai | 12 g | 3,6 g
            """, slope: slope))
            #expect(r.per100 == Nutrients(kcal: 400, protein: 12, fat: 10, carbs: 65), "\(slope)")
        }
    }

    /// Fat with the fiber counted in, as in America.
    @Test func americanLabel() {
        let r = LabelParser.read(Photo.text("""
        Nutrition Facts
        Serving size 1 bar (50g)
        Calories 200
        Total Fat 8g 10%
        Saturated Fat 1g 5%
        Trans Fat 0g
        Cholesterol 0mg 0%
        Sodium 160mg 7%
        Total Carbohydrate 26g 9%
        Dietary Fiber 4g 14%
        Total Sugars 10g
        Protein 8g
        Calcium 40mg 4%
        """))
        #expect(values(r) == [400, 16, 16, 2, 44, 20, 8, 0.8])
        #expect(Set(r.issues) == [.convertedFromServing(50), .saltFromSodium] && r.servingGrams == 50)
    }

    @Test func noLabelAtAll() {
        #expect(LabelParser.read([]).issues == [.noTable])
        let r = LabelParser.read(Photo.text("Šokoladas su riešutais\nGrynasis kiekis 100 g\nGeriausias iki 2027-01-01\nSudėtis: cukrus, kakavos sviestas, pieno riebalai"))
        #expect(r.issues == [.noTable] && r.per100.isEmpty && r.basis == nil)
    }
    /// Whatever the camera brings, the answer is a possible one.
    @Test func noiseIsHarmless() {
        let pieces = ["100 g", "kJ", "295 kcal", "Riebalai", "<", "0,", ",5", "9 9 9", "%", "Fat 1.", "порция", "(", "1-", "-2 g", "Salz 3,5,6 g", "Energie 1 2 3", "·", "£", "12 g 13 g 14 g 15 g"]
        var seed: UInt64 = 7
        func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for _ in 0..<400 {
            let lines = (0..<random(14)).map { _ in
                OCRLine(text: pieces[random(pieces.count)], box: CGRect(x: Double(random(90)) / 100, y: Double(random(90)) / 100, width: 0.1, height: 0.03), confidence: Float(random(10)) / 10)
            }
            let r = LabelParser.read(lines)
            for n in Nutrient.allCases { if let v = r.per100[n] { #expect(v >= 0 && v <= (n == .kcal ? 1265 : 140)) } }
            #expect(r.per100.isEmpty || r.basis != nil)
        }
    }
}
