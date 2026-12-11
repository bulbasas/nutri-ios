import Foundation

/// The words of the three languages, without diacritics and in lower case ("й" is "и", "ė" is "e"), as `TextNormalizer.fold` gives them.
/// All languages are read at once: people mix them, and a Lithuanian product in a Russian phrase is normal.
enum PhraseLexicon {
    /// "word word = value" per line.
    private static func table<V>(_ text: String, _ value: (String) -> V?) -> [String: V] {
        var out: [String: V] = [:]
        for line in text.split(separator: "\n") {
            let p = line.split(separator: "=")
            guard p.count == 2, let v = value(p[1].trimmingCharacters(in: .whitespaces)) else { continue }
            for w in p[0].split(separator: " ") { out[String(w)] = v }
        }
        return out
    }
    private static func set(_ text: String) -> Set<String> { Set(text.split { $0.isWhitespace }.map(String.init)) }

    // MARK: Numbers

    static let numbers: [String: Double] = table("""
    один одна одно одну одного однои vienas viena vieno vienos viena one = 1
    два две двух двумя du dvi dvieju dviem dviems two = 2
    три трех тремя trys tris triju trims trimis three = 3
    четыре четырех четырьмя keturi keturios keturis keturias keturiu keturiais keturiomis four = 4
    пять пяти пятью penki penkios penkis penkias penkiu penkiais penkiomis five = 5
    шесть шести шестью sesi sesios sesis sesias sesiu sesiais sesiomis six = 6
    семь семи семью septyni septynios septynis septynias septyniu seven = 7
    восемь восьми astuoni astuonios astuonis astuonias astuoniu eight = 8
    девять девяти devyni devynios devynis devynias devyniu nine = 9
    десять десяти desimt desimties ten = 10
    одиннадцать одиннадцати vienuolika vienuolikos eleven = 11
    двенадцать двенадцати dvylika dvylikos twelve = 12
    тринадцать тринадцати trylika trylikos thirteen = 13
    четырнадцать четырнадцати keturiolika keturiolikos fourteen = 14
    пятнадцать пятнадцати penkiolika penkiolikos fifteen = 15
    шестнадцать шестнадцати sesiolika sesiolikos sixteen = 16
    семнадцать семнадцати septyniolika septyniolikos seventeen = 17
    восемнадцать восемнадцати astuoniolika astuoniolikos eighteen = 18
    девятнадцать девятнадцати devyniolika devyniolikos nineteen = 19
    двадцать двадцати dvidesimt dvidesimties twenty = 20
    тридцать тридцати trisdesimt thirty = 30
    сорок сорока keturiasdesimt forty = 40
    пятьдесят пятидесяти penkiasdesimt fifty = 50
    шестьдесят шестидесяти sesiasdesimt sixty = 60
    семьдесят семидесяти septyniasdesimt seventy = 70
    восемьдесят восьмидесяти astuoniasdesimt eighty = 80
    девяносто девяноста devyniasdesimt ninety = 90
    сто ста = 100
    двести двухсот = 200
    триста трехсот = 300
    четыреста четырехсот = 400
    пятьсот пятисот = 500
    шестьсот шестисот = 600
    семьсот семисот = 700
    восемьсот восьмисот = 800
    девятьсот девятисот = 900
    пара пару пары парочка парочку pora poros couple = 2
    """) { Double($0) }
    /// After a number they multiply it, alone they count once: "two hundred", "du šimtai", "šimtas".
    static let multipliers: [String: Double] = table("""
    десяток десятка десятков desimtis desimti = 10
    дюжина дюжину дюжины tuzinas tuzina tuzinai dozen = 12
    hundred simtas simta simto simtai simtus simtu = 100
    thousand тысяча тысячу тысячи тысяч tukstantis tukstanti tukstanciai tukstancius = 1000
    """) { Double($0) }
    static let fractions: [String: Double] = table("""
    пол половина половину половины половинка половинку половинки половинои puse puses pusele puseles half halves = 0.5
    четверть четверти четвертинка четвертинку ketvirtis ketvirti ketvirtadalis ketvirtadali quarter quarters = 0.25
    треть трети trecdalis trecdali third = 0.3333
    """) { Double($0) }
    static let oneAndHalf = set("полтора полторы полутора pusantro pusantros pusantra")
    static let articles = set("a an")
    /// "целый банан", "visa pakelį": one.
    static let wholeWords = set("целыи целая целую целое visa visas")

    static let approximate = set("""
    около примерно приблизительно где-то почти ~
    apie mazdaug beveik
    about around roughly approximately approx nearly almost circa
    """)
    /// An amount is meant, but it is not a number: the amount stays unknown.
    static let vague = set("""
    несколько немного немножко чуть чуть-чуть много мало
    keli kelis kelios kelias keletas keleta truputi truputis siek tiek daug mazai
    some few little several bit lots many
    """)

    // MARK: Units

    struct UnitWord: Sendable {
        var unit: PhraseUnit
        /// Grams (millilitres) in one, for exact units.
        var factor = 1.0
        /// The volume of this very word: a Russian or Lithuanian glass is 200 ml, an English cup 240 ml.
        var milliliters: Double?
        /// Short forms are units only right after a number: "л", "g".
        var needsNumber = false
    }
    private static let short: [String: UnitWord] = {
        func put(_ words: String, _ u: UnitWord, into d: inout [String: UnitWord]) { for w in set(words) { d[w] = u } }
        var d: [String: UnitWord] = [:]
        put("г гр g gr gm", UnitWord(unit: .gram, needsNumber: true), into: &d)
        put("кг kg", UnitWord(unit: .gram, factor: 1000, needsNumber: true), into: &d)
        put("мл ml", UnitWord(unit: .milliliter, needsNumber: true), into: &d)
        put("cl сл", UnitWord(unit: .milliliter, factor: 10, needsNumber: true), into: &d)
        put("дл dl", UnitWord(unit: .milliliter, factor: 100, needsNumber: true), into: &d)
        put("л l lt ltr", UnitWord(unit: .milliliter, factor: 1000, needsNumber: true), into: &d)
        put("oz ounce ounces", UnitWord(unit: .gram, factor: 28.35, needsNumber: true), into: &d)
        put("lb lbs pound pounds", UnitWord(unit: .gram, factor: 453.6, needsNumber: true), into: &d)
        put("шт vnt pc pcs ea ед", UnitWord(unit: .piece, needsNumber: true), into: &d)
        put("ст st stikl", UnitWord(unit: .glass, milliliters: 200, needsNumber: true), into: &d)
        put("порц porc", UnitWord(unit: .portion, needsNumber: true), into: &d)
        put("уп pak", UnitWord(unit: .pack, needsNumber: true), into: &d)
        put("бут but", UnitWord(unit: .bottle, needsNumber: true), into: &d)
        put("чл tsp tsps", UnitWord(unit: .teaspoon, milliliters: 5, needsNumber: true), into: &d)
        put("стл s tbsp tbsps tbs", UnitWord(unit: .tablespoon, milliliters: 15, needsNumber: true), into: &d)
        return d
    }()
    /// Whole English words.
    private static let whole: [String: UnitWord] = {
        func put(_ words: String, _ u: UnitWord, into d: inout [String: UnitWord]) { for w in set(words) { d[w] = u } }
        var d: [String: UnitWord] = [:]
        put("gram grams gramme grammes", UnitWord(unit: .gram, needsNumber: true), into: &d)
        put("kilo kilos кило kilogram kilograms", UnitWord(unit: .gram, factor: 1000), into: &d)
        put("liter liters litre litres", UnitWord(unit: .milliliter, factor: 1000), into: &d)
        put("milliliter milliliters millilitre millilitres", UnitWord(unit: .milliliter, needsNumber: true), into: &d)
        put("pint pints", UnitWord(unit: .milliliter, factor: 473), into: &d)
        put("piece pieces slice slices clove cloves segment segments wedge wedges rasher rashers", UnitWord(unit: .slice), into: &d)
        put("teaspoon teaspoons teaspoonful", UnitWord(unit: .teaspoon, milliliters: 5), into: &d)
        put("tablespoon tablespoons tablespoonful spoon spoons spoonful spoonfuls", UnitWord(unit: .tablespoon, milliliters: 15), into: &d)
        put("glass glasses", UnitWord(unit: .glass, milliliters: 240), into: &d)
        put("shot shots", UnitWord(unit: .glass, milliliters: 40), into: &d)
        put("cup cups cupful", UnitWord(unit: .cup, milliliters: 240), into: &d)
        put("mug mugs", UnitWord(unit: .cup, milliliters: 300), into: &d)
        put("plate plates plateful", UnitWord(unit: .plate), into: &d)
        put("bowl bowls bowlful", UnitWord(unit: .bowl), into: &d)
        put("portion portions serving servings helping helpings", UnitWord(unit: .portion), into: &d)
        put("scoop scoops", UnitWord(unit: .scoop), into: &d)
        put("handful handfuls", UnitWord(unit: .handful), into: &d)
        put("pinch pinches", UnitWord(unit: .pinch), into: &d)
        put("bottle bottles", UnitWord(unit: .bottle), into: &d)
        put("can cans tin tins", UnitWord(unit: .can), into: &d)
        put("pack packs packet packets package packages bag bags bar bars", UnitWord(unit: .pack), into: &d)
        return d
    }()
    /// Beginnings of the inflected Russian and Lithuanian words. The longest that fits wins.
    private static let beginnings: [(String, UnitWord)] = {
        func rows(_ words: String, _ u: UnitWord) -> [(String, UnitWord)] { set(words).map { ($0, u) } }
        var d: [(String, UnitWord)] = []
        d += rows("грамм gramas gramai gramu gramus gramo", UnitWord(unit: .gram, needsNumber: true))
        d += rows("килограмм kilogramas kilogramai kilogramu kilogramus kilogramo", UnitWord(unit: .gram, factor: 1000))
        d += rows("миллилитр mililitr", UnitWord(unit: .milliliter, needsNumber: true))
        d += rows("литр литра литров литре litras litrai litru litro litrus", UnitWord(unit: .milliliter, factor: 1000))
        d += rows("штук штуч vienet", UnitWord(unit: .piece, needsNumber: true))
        d += rows("ломт кусок куска куску куски куском кусков кусоч дольк долек зубчик riek griezin gabal gabaliuk skiltel", UnitWord(unit: .slice))
        d += rows("saukstel", UnitWord(unit: .teaspoon, milliliters: 5))
        d += rows("ложк ложек ложеч saukst", UnitWord(unit: .tablespoon, milliliters: 15))
        d += rows("стакан stiklin", UnitWord(unit: .glass, milliliters: 200))
        d += rows("бокал bokal taure", UnitWord(unit: .glass, milliliters: 150))
        d += rows("рюмк рюмок taurel", UnitWord(unit: .glass, milliliters: 50))
        d += rows("чашк чашек чашеч puodel puoduk", UnitWord(unit: .cup, milliliters: 200))
        d += rows("кружк кружек", UnitWord(unit: .cup, milliliters: 300))
        d += rows("тарел lekst", UnitWord(unit: .plate))
        d += rows("миск мисок мисоч dubenel dubuo dubens dubeni", UnitWord(unit: .bowl))
        d += rows("порци porcij", UnitWord(unit: .portion))
        d += rows("кубик kubel", UnitWord(unit: .piece))
        d += rows("шарик kausel rutuliuk", UnitWord(unit: .scoop))
        d += rows("горст горсточ жмен sauja sauj", UnitWord(unit: .handful))
        d += rows("щепот ziupsn", UnitWord(unit: .pinch))
        d += rows("бутыл butel", UnitWord(unit: .bottle))
        d += rows("банка банки банку банок банкои баноч skardin stiklain", UnitWord(unit: .can))
        d += rows("пачк пачек упаков пакет плитк плиток pakel pakuot pakuoc plytel", UnitWord(unit: .pack))
        return d.sorted { $0.0.count > $1.0.count }
    }()

    /// English units are also parts of names ("protein bar", "soup bowl"), so they need a number, an article or "of" next to them.
    static func isEnglishUnit(_ word: String) -> Bool { whole[word] != nil && word != "кило" }
    static let unitsAtStart = set("cup glass bowl plate mug bottle slice piece spoon tablespoon teaspoon handful portion serving scoop pinch")

    static func unit(_ word: String) -> UnitWord? {
        if let u = short[word] ?? whole[word] { return u }
        guard word.count >= 4 else { return nil }
        return beginnings.first { word.hasPrefix($0.0) }?.1
    }
    /// "чайная ложка", "ложка столовая", "arbatinis šaukštelis": the word that says which spoon.
    static func spoonKind(_ word: String) -> PhraseUnit? {
        if word.hasPrefix("чаин") || word.hasPrefix("arbatin") || word == "tea" { return .teaspoon }
        if word.hasPrefix("столов") || word.hasPrefix("valgom") || word == "table" { return .tablespoon }
        if word.hasPrefix("мерн") || word.hasPrefix("matavim") || word.hasPrefix("matuokl") { return .scoop }
        if word.hasPrefix("десертн") || word.hasPrefix("desertin") || word == "dessert" { return .dessertSpoon }
        return nil
    }
    /// The same in short: "ч. л.", "ст. л.", "a. š.", "v. š.", "arb. š.".
    static func shortSpoon(_ first: String, _ second: String) -> PhraseUnit? {
        let second = second.hasPrefix("ложк") || second.hasPrefix("ложек") ? "л" : second.hasPrefix("saukst") ? "s" : second
        switch (first, second) {
        case ("ч", "л"), ("чаин", "л"), ("a", "s"), ("arb", "s"): return .teaspoon
        case ("ст", "л"), ("стол", "л"), ("v", "s"), ("valg", "s"): return .tablespoon
        case ("д", "л"), ("дес", "л"), ("d", "s"): return .dessertSpoon
        default: return nil
        }
    }
    static func milliliters(_ spoon: PhraseUnit) -> Double { spoon == .teaspoon ? 5 : spoon == .dessertSpoon ? 10 : 15 }
    static let abbreviations = set("st s г гр кг мл л дл шт ч ст стол чаин дес д уп бут порц ед g gr kg ml l dl vnt pc pcs tsp tbsp oz lb v a s d arb valg stikl porc pak but")

    static func isEgg(_ w: String) -> Bool { ["яиц", "яичк", "kiausin", "egg"].contains(where: w.hasPrefix) }
    /// "большая", "didelė" against "большие", "dideli".
    static func isSingular(_ w: String) -> Bool { !["ие", "ые", "их", "ых", "li", "les", "liu", "zi", "zos", "zu", "ziai"].contains(where: w.hasSuffix) }
    static func size(_ word: String) -> PhraseAmount.Size? {
        if ["небольш", "маленьк", "мелк", "mazas", "maza", "mazo", "mazos", "mazi", "mazu", "mazus", "mazyt", "nedidel"].contains(where: word.hasPrefix)
            || ["small", "little", "tiny"].contains(word) { return .small }
        if ["больш", "крупн", "огромн", "didel", "didziul", "dideli"].contains(where: word.hasPrefix) || ["large", "big", "huge"].contains(word) { return .large }
        return nil
    }
    /// They say nothing about which product it is.
    static func isFillingWord(_ word: String) -> Bool {
        ["средн", "полныи", "полная", "полную", "полнои", "vidutin", "pilna", "pilnas", "pilno"].contains(where: word.hasPrefix) || ["medium", "full", "heaped", "level"].contains(word)
    }

    // MARK: Meals, days, the words around

    static let meals: [String: Meal] = table("""
    завтрак завтрака завтраку завтраком pusryciai pusryciams pusrycius breakfast = breakfast
    обед обеда обедом ланч pietus pietums lunch = lunch
    ужин ужина ужином vakariene vakarienei vakarienes dinner supper = dinner
    перекус перекуса перекусом полдник полдника uzkandis uzkandziui uzkandziams uzkandziai pavakariai pavakariams priespieciai priespieciams snack snacks = snack
    """) { Meal(rawValue: $0) }
    static let mealPrepositions = set("на в за к во per uz for at as during my")

    static let days: [String: Int] = table("""
    сегодня siandien today = 0
    вчера vakar yesterday = -1
    позавчера uzvakar = -2
    """) { Int($0) }
    static let timeWords = set("утра вечера дня ночи часов часа час val valanda valandos valandu ryto vakaro am pm oclock")

    static let and = set("и ir and & плюс plius plus а также taip pat bei")
    static let with = set("с со su with w/")
    /// "2 яйца по 60 г", "2 x 60 g".
    static let times = set("по po x х × раз раза kart kartus kartai times")
    static let each = set("each каждое каждыи каждая каждого kiekvienas kiekviena")
    static let without = set("без be without no")
    /// They stand between two foods: "съел яйцо выпил кофе".
    static let breaks = set("""
    съел съела съели сьел сьела поел поела покушал покушала скушал скушала выпил выпила выпили попил попила ел ела пил пила еще потом затем
    suvalgiau valgiau valgem isgeriau geriau dar paskui tada veliau
    ate had drank have eaten then also
    """)
    /// Dropped at the beginning and at the end of a name.
    static let filler = set("""
    я мы была был было были у меня запиши записать запишите добавь добавить добавьте пожалуиста просто утром вечером днем ночью на в за из от для
    это там где-то примерно около всего поздно рано позднии раннии жирности жирностью
    as buvo man irasyk pridek prasau per ryte vakare diena pietu po is uz visko riebumo
    i we just log add please this morning evening the of my me for at it was from some on in
    """)
    /// Words a search is better without.
    static let searchStop = set("жирности жирностью riebumo с со и в на из для по под от или su ir ant is i uz per prie with and of in on the a an for from or")

    static let calories = set("ккал калории калория калорию калориями кал kcal calories calorie cal kkal kaloriju kalorijos kalorija")
    /// "сухой завтрак", "breakfast cereal" are foods.
    static let notMealBefore = set("сухои сухие сухого сухих бизнес business")
    static let notMealAfter = set("cereal cereals sausage sausages burrito bar bars meat roll biscuit")
    /// "с горкой": says nothing about the food.
    static let heaped = set("горкои горки верхом kaupu kaupo")

    // MARK: Cases: does a word belong to the amount before it?

    /// "200 г творога": the word is in the genitive, so it goes with the amount, while "200 г яйцо" starts a new food.
    static func isGenitive(_ w: String) -> Bool {
        if WordForms.isCyrillic(w) {
            return genitives.contains(w) || ["ого", "его", "ов", "ев", "ы", "и", "ых", "их"].contains(where: w.hasSuffix) && !["чаи", "суши", "спагетти", "киви", "чили"].contains(w)
        }
        return ["o", "os", "es", "aus", "ies", "ens", "u"].contains(where: w.hasSuffix) && !numbersLike.contains(w)
    }
    private static let numbersLike = set("tofu avokado")
    /// Masculine and neuter: "-а" and "-я" alone do not tell "творога" from "каша".
    private static let genitives = set("""
    творога сыра хлеба риса супа борща салата сока чая меда лука чеснока банана апельсина лимона огурца помидора перца молока масла мяса пива вина кефира иогурта
    сахара шоколада маионеза соуса кетчупа арахиса миндаля картофеля винограда арбуза торта омлета плова гороха лосося тунца хумуса протеина изюма бульона
    компота кваса печенья мороженого варенья зефира шашлыка фарша авокадо кофе какао филе мороженое лаваша батона пирога теста сала окорока бекона
    """)
    /// "с огурцами и помидорами": the second word depends on "с" too.
    static func isInstrumental(_ raw: String, _ w: String) -> Bool {
        if WordForms.isCyrillic(w) { return ["ом", "ем", "ои", "еи", "ою", "ами", "ями", "ью", "ым", "им"].contains(where: w.hasSuffix) && w != "чаи" }
        // "ė" at the end is the nominative, "e" the instrumental.
        return ["u", "ais", "omis", "emis", "imis", "umi", "e", "a"].contains(where: w.hasSuffix) && raw.lowercased().last != "ė" && !isDrink(w)
    }

    // MARK: Names that keep "with" and "and"

    /// "Бутерброд с сыром" is one thing, "чай с сахаром" is two.
    static func isFilledDish(_ word: String) -> Bool {
        filledDishes.contains { word.hasPrefix($0) }
    }
    private static let filledDishes: [String] = Array(set("""
    бутерброд сэндвич сендвич бургер гамбургер хот-дог шаурм шаверм булоч булк пирог пирож пирожк пицц вареник пельмен блин сырник оладь запеканк
    салат суп борщ омлет рулет круассан торт кекс маффин иогурт морожен печенье печенья шоколад лазань ролл лаваш чебурек хачапур хинкал кнедлик
    sumustin burger hamburger kebab bandel pyrag pyragel koldun virtin blyn varskec salot misrain sriub pica omlet suktin tort keks jogurt ledai ledu sausain sokolad
    lazan cepelin kibin apkep
    sandwich sandwiches burrito wrap bagel bun pie pizza dumpling ravioli pancake pancakes waffle salad soup omelet omelette cake muffin yogurt yoghurt ice-cream
    cookie cookies chocolate lasagna
    """))
    /// "Борщ с хлебом", "блины со сметаной": served with it, not made of it. Two foods, unlike "бутерброд с маслом".
    static func isServed(_ dish: String, with w: String) -> Bool {
        served.contains(where: dish.hasPrefix) && toppings.contains(where: w.hasPrefix)
            || yogurt.contains(where: dish.hasPrefix) && onYogurt.contains(where: w.hasPrefix)
    }
    /// "Yogurt with strawberries" is sold as such, yogurt with honey or nuts is put together at home.
    private static let yogurt = ["иогурт", "jogurt", "yogurt", "yoghurt"]
    private static let onYogurt = Array(set("""
    мед варень джем сироп орех гранол мюсл хлоп банан медом med medu uogien dzem sirup riesut granol musl dribsn banan honey jam syrup nuts walnut almond muesli oats
    """))
    private static let served = Array(set("""
    салат суп борщ блин сырник оладь вареник пельмен хинкал кнедлик омлет sriub salot misrain blyn varskec koldun virtin cepelin omlet
    soup salad pancake dumpling ravioli omelet
    """))
    private static let toppings = Array(set("""
    хлеб батон сметан мед варень джем повидл сироп сгущ кетчуп маионез масл чае кофе duon baton grietin med uogien dzem sirup kecup majonez sviest arbat kav
    bread honey jam syrup sour ketchup mayo butter toast
    """))
    private static let pairs = set("mac+cheese macaroni+cheese fish+chips ham+cheese butter+jelly oil+vinegar salt+vinegar sweet+sour")
    static func isPair(_ a: String, _ b: String) -> Bool { pairs.contains(a + "+" + b) }
    static func isDrink(_ word: String) -> Bool {
        ["coffee", "tea", "juice", "milk", "water", "beer", "wine", "cola", "coke", "lemonade", "latte", "cappuccino", "kava", "arbat", "sult", "кофе", "чаи", "сок"]
            .contains(where: word.hasPrefix)
    }
}
