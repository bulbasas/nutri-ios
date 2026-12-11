import Foundation

/// What a spoon, a slice or a piece usually weighs, in grams of the part that is eaten. These are assumptions: the app always asks to check them.
/// Where nothing sensible can be said, there is no number.
enum TypicalWeights {
    struct Row: Sendable {
        /// Beginnings of folded words; "=word" the whole word; "a+b" both words.
        var keys: [String]
        var weights: [PhraseUnit: Double] = [:]
        /// Grams in a millilitre, for spoons, glasses and cups.
        var density: Double?
        var isDrink = false
        /// What goes into a cup of coffee or tea when nobody says how much: g, ml of a drink.
        var added: Double?
    }

    /// "keys | unit=grams ...". d: density, drink: a drink, added: into a cup. The first row that fits a word wins, so special words come before general ones.
    static let rows: [Row] = {
        var out: [Row] = []
        for line in text.split(separator: "\n") {
            let p = line.split(separator: "|")
            guard p.count == 2 else { continue }
            var r = Row(keys: p[0].split(separator: " ").map(String.init))
            for pair in p[1].split(separator: " ") {
                let kv = pair.split(separator: "=")
                if kv.count == 1 { r.isDrink = kv[0] == "drink"; if r.isDrink { r.density = 1 } } else if kv[0] == "d" { r.density = Double(kv[1]) }
                else if kv[0] == "added" { r.added = Double(kv[1]) }
                else if let u = PhraseUnit(rawValue: String(kv[0])) { r.weights[u] = Double(kv[1]) }
            }
            out.append(r)
        }
        return out
    }()

    private static let text = """
    cherr+tomato vysnin+pomidor черри | piece=15 portion=100
    egg+white белок+яичн белк+яиц | piece=33
    egg+sandwich egg+sandwiches | piece=120
    egg+salad | portion=150 d=0.95
    eggplant баклажан baklazan | piece=250 portion=150
    перепелин putpel quail | piece=10
    яичниц+яиц омлет+яиц kiausinien+kiausini omlet+kiausini omelet+egg scrambled+egg | piece=60 portion=120 plate=150
    яичниц kiausinien scrambled | portion=120 plate=150 piece=120
    =яиц яицо яица яицу яицом яицам яичк яичек kiausin =egg =eggs | piece=50 portion=100
    омлет omlet omelet | piece=150 portion=150 plate=180
    сырник varskec varsketuk | piece=60 portion=180
    сырок =сырка =сырки =сырков surel | piece=45
    булгур bulgur кускус kuskus couscous киноа kinva quinoa | plate=200 portion=180 tablespoon=20 d=0.75
    творог =творо творож varsk cottage+cheese | tablespoon=20 teaspoon=7 portion=150 pack=200 d=0.95
    =сыр =сыра =сыру =сыром =сыре =сыры =suris =surio =suriu =suri =suriai =cheese =cheeses моцарел mocarel mozzarel | slice=20 portion=30 d=0.45
    сливк grietinel =cream | tablespoon=15 portion=30 d=1 added=15
    сметан grietin sour+cream | tablespoon=20 teaspoon=8 portion=30 d=1
    мороженн морожен =ledai =ledu =ledus ice+cream | portion=70 scoop=50 piece=70 cup=100
    иогурт jogurt yogurt yoghurt | portion=150 piece=125 pack=125 cup=200 tablespoon=20 d=1.03
    протеин protein baltym+milt baltym+gerim | scoop=30 portion=30 d=0.4

    картош картофелин картофел bulv =potato =potatoes | piece=100 portion=200 plate=250 d=0.65
    пюре =pure =puree mashed | portion=200 plate=250 tablespoon=30
    драник blynai+bulvin latke | piece=60 portion=180
    морков morkyt =morka =morkos =morku =morkas carrot | piece=75 slice=5 portion=100 d=0.5
    лук =svogunas svogun onion | piece=90 tablespoon=10 slice=10 d=0.6
    чеснок cesnak garlic | slice=4 piece=4
    огур agurk cucumber | piece=100 slice=7 portion=100
    томат помидор pomidor tomato | piece=120 slice=20 portion=100
    перец перца перцы paprik bell+pepper | piece=130 slice=15 portion=100
    авокад avokad avocado | piece=140 slice=15 portion=70
    капуст kopust cabbage | portion=150 plate=150 d=0.35
    свекл бурак burok beet | piece=120 portion=100
    кабачк cukin zucchini courgette | piece=250 portion=150
    брокол brokol broccoli | portion=150 d=0.4
    кукуруз kukuruz =corn | piece=150 can=240 tablespoon=15 portion=100 d=0.65
    горошек горошк фасол zirn zirnel pupel =peas =beans =bean | can=240 tablespoon=15 portion=120 d=0.75
    гриб шампиньон gryb pievagryb mushroom | piece=15 portion=100 d=0.35
    оливк маслин alyvuog olive+pitted =olives =olive | piece=4 portion=20 d=0.6
    зелен петрушк укроп салатн+лист krap petrazol parsley dill lettuce spinach шпинат spinat | portion=20 tablespoon=3 handful=15 d=0.15

    яблок яблоч+=яблочко obuol =apple =apples | piece=170 slice=20 portion=170
    груш kriaus =pear =pears | piece=170 slice=20
    банан banan | piece=120 slice=6
    мандарин mandarin tangerin clementin | piece=70 slice=8
    апельсин apelsin =orange =oranges | piece=150 slice=15
    грейпфрут greipfrut grapefruit | piece=230 slice=20
    =лимон лимонч citrin =lemon лаим lime | piece=80 slice=7 added=7
    киви kivi kiwi | piece=75
    персик нектарин persik nektarin peach nectarine | piece=130
    абрикос abrikos apricot | piece=35
    =слива =сливы =слив =сливу slyv =plum =plums | piece=35
    виноград vynuog grape | piece=5 portion=120 handful=80 d=0.65
    клубник земляник brask strawberr | piece=12 portion=150 handful=70 d=0.6
    черешн вишн tresn vysn cherr | piece=8 portion=120 handful=70 d=0.6
    малин голубик черник смородин брусник клюкв ягод aviet mely silaug serbent spanguol uogos uogu raspberr blueberr berr currant cranberr | portion=120 handful=60 tablespoon=12 d=0.6
    арбуз arbuz watermelon | slice=250 portion=300
    дын melion melon | slice=150 portion=250
    ананас ananas pineapple | slice=80
    манго mango | piece=200
    хурм persimon persimmon | piece=160
    гранат granat pomegranate | piece=170
    финик datul =date =dates | piece=8 handful=40
    чернослив =prune =prunes dziovint+slyv | piece=8 handful=40
    кураг dziovint+abrikos | piece=8 handful=40
    изюм razin raisin | tablespoon=12 teaspoon=4 handful=30 d=0.6

    миндал migdol almond фундук lazdyn hazelnut кешью anakard cashew | piece=1.3 handful=30 tablespoon=10 d=0.6
    арахисов+паст арахисов+масл zemes+sviest riesut+sviest peanut+butter | tablespoon=16 teaspoon=6 d=1.05
    арахис zemes+riesut peanut | piece=0.8 handful=30 tablespoon=10 d=0.6
    грецк graikin walnut | piece=5 handful=30 d=0.45
    орех орешк riesut =nut =nuts | handful=30 portion=30 tablespoon=10 d=0.55
    семечк семечек семян saulegraz =seklos =seklu sunflower =seeds chia чиа льнян linu | handful=25 tablespoon=10 teaspoon=4 d=0.6

    бутерброд сэндвич сендвич sumust sandwich | piece=120
    =toast тост skrebut | piece=30 slice=30
    бургер burger гамбургер | piece=220
    хот+дог hot+dog hotdog desrain | piece=150
    шаурм шаверм kebab | piece=350
    пицц =pica =picos =pizza | slice=110 piece=400
    суши =роллы =ролл =ролла =роллов =susi sushi | piece=25 portion=200
    лаваш lavas tortilij tortilla wrap | piece=60
    круассан круасан kruasan croissant ragel | piece=60
    булоч =булка =булки =булку bandel =bun =buns =roll =rolls bagel | piece=60 slice=30
    хлебц trapuc crispbread cracker | piece=10 slice=10
    =батон =batonas =batono =baton baguette | slice=25 piece=350
    хлеб =duona =duonos =duonai =bread | slice=30 piece=30
    сухар dziuves | piece=8
    лепешк paplotel flatbread pita | piece=80
    пирожк пирожок pyragel =patty kibin | piece=80
    пирожн pyragait brownie cupcake keksiuk muffin маффин кекс | piece=80 slice=60
    пирог =торт =торта =торты tort pyrag =cake =cakes =pie =pies | slice=100 piece=100 portion=100
    блин олад blyn pancake | piece=50 portion=150
    вафл vafl waffle | piece=40
    печенье печеню sausain cookie biscuit | piece=10 handful=40
    пряник meduol gingerbread | piece=30
    конфет saldain =candy =candies =sweet =sweets | piece=12 handful=40
    шоколадк батончик batonel baton+sokolad chocolate+bar protein+bar candy+bar | piece=45 pack=45
    шоколад sokolad chocolate | slice=7 pack=100 piece=7 portion=25
    зефир zefyr marshmallow | piece=30
    халв chalv halva | slice=30 tablespoon=20
    чипс traskuc =chips =crisps | handful=20 pack=150 portion=30 d=0.1
    попкорн spragesi popcorn | handful=8 portion=40 d=0.035

    кукурузн+хлоп kukuruz+dribsn cornflake corn+flake мюсл musli muesli granol гранол =cereal | portion=50 tablespoon=8 handful=25 bowl=50 d=0.3
    овсян+каш овсянк+молок aviz+kos oatmeal porridge | portion=250 plate=250 bowl=300 tablespoon=25 d=1
    =овсян овсян aviz oats | portion=50 tablespoon=8 d=0.4
    каш =kose =koses | portion=250 plate=250 bowl=300 tablespoon=25 d=1
    греч grik buckwheat | plate=200 portion=180 tablespoon=20 d=0.8
    =рис =риса =рисом ryz =rice | plate=200 portion=180 tablespoon=20 d=0.8
    перлов перловк манн пшен круп kruop =barley =millet | plate=200 portion=200 tablespoon=15 d=0.8
    макарон паст спагет лапш вермишел makaron spagec pasta spaghetti noodle | plate=220 portion=200 tablespoon=20 pack=80 d=0.55
    плов plov pilaf risotto ризотто rizot | plate=300 portion=250
    мука муки муку мукои milt =flour | tablespoon=10 teaspoon=3 d=0.55
    отруб selen bran | tablespoon=4 teaspoon=1.5 d=0.25

    пельмен koldun | piece=12 portion=200 plate=250
    вареник virtin dumpling | piece=20 portion=200 plate=250
    хинкал | piece=50
    цепелин cepelin | piece=220
    голубц balandel | piece=150
    лазан lazan | slice=250 piece=250 portion=250
    котлет тефтел зраз kotlet cutlet | piece=80 portion=100
    фрикадел kukul meatball | piece=25 portion=100
    наггетс nugget | piece=18 portion=100
    сосис desrel frankfurter | piece=50
    сардел sardel | piece=90
    колбас desr =sausage =sausages salami салям | slice=12 piece=90 portion=50
    ветчин kumpi =ham =hams | slice=15 portion=50
    бекон =сал грудинк sonin lasin bacon | slice=15 portion=30
    шашлык saslyk kebab+meat | portion=200 piece=40
    стеик steik steak | piece=200 portion=200
    отбивн karbonad muse schnitzel шницел snicel | piece=130 portion=130
    грудк krutinel breast филе =file fillet filet | piece=150 portion=120 slice=20
    окорочок окорочк бедр голен blauzdel slaunel drumstick thigh | piece=100
    крылыш крылышк sparnel wing | piece=35
    кури vistien chicken индеик kalakutien turkey говядин jautien beef свинин kiaulien pork телятин versien veal баранин avien lamb мяс =mesa =mesos meat утк antien duck | slice=40 portion=120 piece=120
    селедк сельд silk herring | piece=100 slice=15 portion=80
    тунц tunas =tuno tuna | can=120 portion=100
    шпрот sprot sprat | piece=10 can=110
    семг лосос форел lasis upetak salmon trout | slice=20 portion=120 piece=120
    рыб треск хек минта =zuvis =zuvies =zuvi zuvien menk fish =cod =hake | piece=120 portion=120
    креветк krevet shrimp prawn | piece=8 portion=100
    тофу =tofu | slice=30 portion=100

    суп борщ =щи =щеи солянк окрошк рассольник =уха =ухи sriub barsc saltibarsc =soup =soups =broth бульон sultin | plate=300 bowl=300 portion=300 cup=250 d=1
    салат salot misrain =salad =salads | plate=180 bowl=200 portion=150 tablespoon=25 d=0.6
    рагу трош troskin stew гуляш gulias goulash | plate=300 portion=250 bowl=300
    запеканк apkep casserole | slice=150 piece=150 portion=180

    alyvuog+aliej =масло+раст подсолнечн+масл оливков+масл растительн+масл кунжутн+масл aliej =oil =oils | tablespoon=14 teaspoon=5 d=0.92
    масл sviest =butter | tablespoon=14 teaspoon=5 slice=10 piece=10 portion=10 pack=180 d=0.95
    маионез majonez mayo | tablespoon=15 teaspoon=5 d=1
    кетчуп kecup ketchup соус padaz =sauce горчиц garstyc mustard | tablespoon=17 teaspoon=6 portion=30 d=1.1
    хумус humus hummus | tablespoon=20 teaspoon=8 portion=50 d=1.05
    =med =мед =меда =меду =медом honey | tablespoon=21 teaspoon=7 d=1.4 added=7
    варень джем повидл uogien dzem =jam =jams | tablespoon=20 teaspoon=7 d=1.3
    сгущ kondensuot condensed | tablespoon=20 teaspoon=7 can=380 d=1.3
    сахар cukr =sugar | teaspoon=5 tablespoon=15 piece=5 d=0.85
    =соль =соли =солью =druska =druskos =salt | teaspoon=6 tablespoon=18 pinch=0.5 d=1.2
    какао kakav cocoa | teaspoon=2.5 tablespoon=7 d=0.45

    эспрессо espress | piece=30 portion=30 cup=30 drink
    латте =latte | piece=300 portion=300 drink
    капучин kapucin cappuccin | piece=200 portion=200 drink
    =кофе =кофеек kava =kavos =kavu coffee =чаи =чаек arbat =tea =teas | piece=200 portion=200 drink
    пиво пива пивк =alu =alus =alaus =beer =beers сидр sidr cider | piece=500 bottle=500 can=500 portion=500 drink
    =вино =вина =вином vyn =wine =wines шампанск sampan champagne prosecco просекко | bottle=750 piece=150 portion=150 glass=150 drink
    водк коньяк виски degtin brend viski vodka whisky whiskey | piece=50 portion=50 glass=50 d=0.95
    =кола =колы =колу кока+кол coca+col =cola =coke лимонад limonad lemonade спраит sprite фант fanta энергетик energetin | can=330 bottle=500 piece=330 portion=330 drink
    =сок =сока =соки =соком =sultys =sulciu =sultis =juice =juices компот kompot морс квас =gira =giros | piece=200 portion=200 bottle=330 pack=200 drink
    =вода =воды =воду =водои vand =water минералк mineralin | bottle=500 piece=200 portion=200 drink
    молок =pien pienas pieno piena pienu =milk кефир kefyr kefir ряженк простокваш ragut+pien rugusis rugpien pasuk buttermilk аиран airan | portion=200 pack=1000 bottle=1000 drink added=30
    смузи =smoothie glotnut коктеил kokteil shake | piece=300 portion=300 drink
    """

    /// The rows for a name, the best first: pairs of words, then the word that names the food, then the others.
    private static func matches(_ name: String) -> [Row] {
        let words = WordForms.content(name)
        guard !words.isEmpty else { return [] }
        func fits(_ key: String, _ w: String) -> Bool {
            if key.hasPrefix("=") { return w == key.dropFirst() }
            return w.hasPrefix(key)
        }
        var found = rows.filter { r in
            r.keys.contains { k in let both = k.split(separator: "+").map(String.init); return both.count > 1 && both.allSatisfy { k in words.contains { fits(k, $0) } } }
        }
        let head = WordForms.head(ofName: name)
        for w in [head].compactMap({ $0 }) + words.filter({ $0 != head }) {
            // The stem too: "чаем" is "чаи", "сливок" is "сливк".
            let forms = [w] + WordForms.stems(w)
            if let r = rows.first(where: { r in r.keys.contains { k in !k.contains("+") && forms.contains { fits(k, $0) } } }) { found.append(r) }
        }
        return found
    }

    static func isDrink(_ name: String) -> Bool { matches(name).first?.isDrink ?? false }
    static func isSugar(_ name: String) -> Bool { WordForms.content(name).first.map { w in ["сахар", "cukr", "sugar"].contains(where: w.hasPrefix) } ?? false }
    static func comesInBottles(_ name: String) -> Bool { matches(name).first.map { $0.isDrink && $0.weights[.bottle] != nil } ?? false }
    /// A food that is counted in pieces: "полбанана" is half of one.
    static func hasPiece(_ word: String) -> Bool { matches(word).first?.weights[.piece] != nil }
    /// Grams in a millilitre. nil: not known, about 1 for anything wet.
    static func density(_ name: String) -> Double? { matches(name).first?.density }

    /// What the table says for this very unit, without arithmetic.
    static func said(_ unit: PhraseUnit, _ name: String) -> Double? { matches(name).first?.weights[unit] }

    /// One of it when nothing was said: a piece; a portion or a handful where that is more than two pieces ("виноград", "пельмени",
    /// "миндаль") or there is no piece. nil: the table knows only spoons of it, or nothing.
    static func usualUnit(_ name: String) -> PhraseUnit? {
        let counted: [PhraseUnit] = [.piece, .portion, .handful]
        guard let r = matches(name).first(where: { r in counted.contains { r.weights[$0] != nil } }) else { return nil }
        let piece = r.weights[.piece] ?? 0
        return [PhraseUnit.portion, .handful].first { (r.weights[$0] ?? 0) > 2 * piece } ?? .piece
    }
    /// How much of it goes into a cup of coffee or tea: milk, cream, lemon, honey. ml of a drink, g of anything else.
    static func added(_ name: String) -> (amount: Double, isDrink: Bool)? {
        matches(name).first.flatMap { r in r.added.map { ($0, r.isDrink) } }
    }

    /// One unit of this food in grams. nil: nobody can say without knowing the product.
    static func grams(_ unit: PhraseUnit, _ name: String, milliliters: Double?) -> Double? {
        let rows = matches(name)
        if let g = rows.first?.weights[unit] { return g }
        switch unit {
        case .gram, .milliliter: return 1
        case .teaspoon, .dessertSpoon, .tablespoon, .glass, .cup:
            guard let ml = milliliters else { return nil }
            // The row of a spoon is better than arithmetic: "2 glasses" of sour cream follow from its spoon.
            if let spoon = rows.first?.weights[.tablespoon], rows.first?.density == nil { return spoon * ml / 15 }
            return ml * (rows.first?.density ?? 1)
        case .plate: return rows.first?.weights[.portion] ?? 250
        case .bowl: return rows.first?.weights[.plate] ?? rows.first?.weights[.portion] ?? 300
        case .handful: return 30
        case .pinch: return 0.5
        case .bottle: return rows.first?.isDrink == true ? 500 : nil
        case .piece, .slice, .portion, .scoop, .can, .pack:
            // The main word says nothing ("варёный" ...): the next one may.
            return rows.dropFirst().lazy.compactMap { $0.weights[unit] }.first
        }
    }
}

extension PhraseAmount {
    /// Nothing was said of this food. One piece or portion as the table counts it (`TypicalWeights.usualUnit`); what usually goes into
    /// a cup ("кофе с молоком"); a drink the table does not know, a cup; anything else, the product's own portion.
    static func assumed(_ name: String, food: Food? = nil, isAdded: Bool = false) -> PhraseAmount {
        if isAdded, let a = TypicalWeights.added(name) { return PhraseAmount(count: a.amount, unit: a.isDrink ? .milliliter : .gram, isAssumed: true) }
        if let unit = TypicalWeights.usualUnit(name) { return PhraseAmount(count: 1, unit: unit, isAssumed: true) }
        if food?.basis == .ml { return PhraseAmount(count: 1, unit: .cup, unitMilliliters: 200, isAssumed: true) }
        return PhraseAmount(count: 1, unit: .portion, isAssumed: true)
    }

    /// The amount in grams (or ml for a food counted in ml), and how sure that is. nil: only the person can say.
    func weight(of name: String, food: Food?) -> (grams: Double, origin: FoodLogDraft.GramsOrigin)? {
        guard count > 0, count.isFinite else { return nil }
        // Nobody said it: a usual weight, wherever the number comes from.
        if isAssumed {
            var a = self
            a.isAssumed = false
            return a.weight(of: name, food: food).map { ($0.grams, .typical) }
        }
        func rounded(_ v: Double) -> Double { v < 10 ? NutritionMath.round(v, digits: 1) : NutritionMath.round(v) }
        let words = name + " " + (food?.name ?? "")
        let density = TypicalWeights.density(name) ?? food.flatMap { TypicalWeights.density($0.name) }
        switch unit {
        case .gram:
            guard food?.basis == .ml, let d = density, abs(d - 1) > 0.05 else { return (rounded(count), .stated) }
            return (rounded(count / d), .typical)
        case .milliliter:
            if food?.basis == .ml { return (rounded(count), .stated) }
            return (rounded(count * (density ?? 1)), density.map { abs($0 - 1) <= 0.05 } ?? false ? .stated : .typical)
        default: break
        }
        if let food, let one = Self.portion(unit, size, unitMilliliters, of: food, name: name) {
            // A piece in a foreign catalogue may be something else: an "Italian meatball" of 19 g is no котлета.
            let usual = food.isMine || food.source == .openFoodFacts || size != nil ? nil : TypicalWeights.said(unit, name)
            guard let usual, max(one / usual, usual / one) > 1.5 else { return (rounded(count * one), .product) }
            return (rounded(count * usual), .typical)
        }
        if food?.basis == .ml, let ml = unitMilliliters { return (rounded(count * ml), .typical) }
        let one = TypicalWeights.grams(unit, name, milliliters: unitMilliliters) ?? (food == nil ? nil : TypicalWeights.grams(unit, words, milliliters: unitMilliliters))
        guard let one else { return nil }
        let factor = [.piece, .slice, .plate, .bowl, .portion, .handful].contains(unit) ? (size == .large ? 1.3 : size == .small ? 0.7 : 1) : 1
        return (rounded(count * one * factor), .typical)
    }

    /// The product's own portion for this unit: "1 large" of an egg, "1 slice", "порция".
    private static func portion(_ unit: PhraseUnit, _ size: Size?, _ milliliters: Double?, of food: Food, name: String) -> Double? {
        func has(_ p: FoodPortion, _ keys: [String]) -> Bool {
            let words = TextNormalizer.words(p.name)
            return keys.contains { k in words.contains { $0.hasPrefix(k) } }
        }
        /// "2 slices" weighs twice a slice.
        func one(_ p: FoodPortion) -> Double {
            var n = p.name.drop { $0 == " " }.prefix { $0.isNumber || ".,/".contains($0) }
            while let l = n.last, !l.isNumber { n.removeLast() }
            let f = n.split(separator: "/").compactMap { NumberText.parse(String($0)) }
            let count = f.count == 2 && f[1] > 0 ? f[0] / f[1] : f.first ?? 1
            // "30 g" is a weight, not thirty of something.
            return count > 0 && count <= 20 && !has(p, ["g", "г", "ml", "мл", "gr", "гр"]) ? p.grams / count : p.grams
        }
        /// "1 cup slices" is a cup, not a slice.
        func first(_ keys: [String]) -> Double? {
            food.portions.first { has($0, keys) && !has($0, ["cup", "racc"]) }.map(one)
        }
        func cup() -> Double? { food.portions.first { has($0, ["cup"]) }.map(one) }
        switch unit {
        case .gram, .milliliter: return nil
        case .piece:
            if size == .large, let g = first(["large", "крупн", "больш", "didel"]) { return g }
            if size == .small, let g = first(["small", "маленьк", "мелк", "mazas", "maza"]) { return g }
            if let g = first(["medium", "средн", "vidutin"]) { return g }
            let head = WordForms.head(ofName: name).map { Array(WordForms.stems($0)) } ?? []
            if let g = first(["шт", "vnt", "vienet", "piece", "pcs", "whole", "each", "item", "fruit"] + head.filter { $0.count >= 3 }) { return g }
            // The server sends the first few portions only. "Large" is the usual egg; where "small" comes first, the middle one is missing.
            return first(["small"]) == nil ? first(["large"]) : nil
        case .slice: return first(["slice", "ломт", "кус", "riek", "griezin", "gabal", "дольк", "skiltel", "piece", "wedge", "clove", "зубчик"])
        case .teaspoon: return first(["tsp", "teaspoon", "чаин", "arbatin", "saukstel"])
        case .tablespoon: return first(["tbsp", "tablespoon", "столов", "ложк", "valgom", "saukst"]).flatMap { first(["tsp", "teaspoon", "чаин", "arbatin"]) == $0 ? nil : $0 }
        case .dessertSpoon: return first(["desert", "десерт"])
        // Catalogues give the American cup of 240 ml; a glass here holds 200.
        case .glass: return first(["glass", "стакан", "stiklin"]) ?? cup().flatMap { g in milliliters.map { g * $0 / 240 } }
        case .cup: return first(["чашк", "puodel"]) ?? cup().map { $0 * (milliliters ?? 240) / 240 }
        case .portion: return first(["serving", "порц", "porc", "portion"]) ?? food.portions.first { !has($0, ["cup", "oz", "lb", "quart"]) }.map(one)
        case .plate: return first(["plate", "тарел", "lekst"])
        case .bowl: return first(["bowl", "миск", "dubenel", "dubuo"])
        case .scoop: return first(["scoop", "мерн", "kausel", "шарик"])
        case .handful: return first(["handful", "горст", "sauj"])
        case .pinch: return nil
        case .bottle: return first(["bottle", "бутыл", "butel"])
        case .can: return first(["can", "банк", "skardin", "tin"])
        case .pack: return first(["pack", "пачк", "упаков", "pakel", "pakuot", "пакет", "bar", "плитк", "plytel"])
        }
    }
}
