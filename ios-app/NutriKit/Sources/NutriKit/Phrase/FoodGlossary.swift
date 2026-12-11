import Foundation

/// The ordinary food behind an ordinary word. The catalogue answers "egg" with dried yolk first and "молоко" with goat's milk, and most of its names
/// are English only. So a plain word is also asked for as the catalogue calls the usual food. The app only suggests it: the person checks.
/// Cooked where people log cooked food (rice, meat), as bought otherwise.
enum FoodGlossary {
    struct Entry: Hashable { var query: String; /* Nothing in the name says it is some other kind. */ var isPlain: Bool }

    /// The row for a name: pairs of words first, then the word that names the food.
    static func entry(_ name: String, _ amount: PhraseAmount? = nil) -> Entry? {
        guard var e = entry(of: name), e.query != "-" else { return nil }
        // "2 ложки овсянки" and "50 г овсянки" are flakes, a plate of it is porridge.
        if e.query == porridge, let a = amount, a.unit == .gram ? a.count <= 100 : [.tablespoon, .teaspoon, .handful].contains(a.unit) || (a.unit == .glass && !name.lowercased().hasPrefix("oat")) { e.query = "oats rolled" }
        return e
    }
    private static let porridge = "cereals oats cooked water"
    private static func entry(of name: String) -> Entry? {
        let words = WordForms.content(name)
        guard !words.isEmpty, words.count <= 4 else { return nil }
        func fits(_ key: Substring, _ w: String) -> Bool { key.hasPrefix("=") ? w == key.dropFirst() : w.hasPrefix(key) }
        func entry(_ row: Row, _ keys: [Substring]) -> Entry {
            let isEgg = row.query.hasPrefix("egg")
            let rest = words.filter { w in !keys.contains { fits($0, w) } && !means(w, nothing) && !(isEgg && means(w, chicken)) }
            return Entry(query: row.query, isPlain: rest.isEmpty)
        }
        for row in rows {
            for key in row.pairs where key.allSatisfy({ k in words.contains { fits(k, $0) } }) { return entry(row, key) }
        }
        guard let head = WordForms.head(ofName: name) else { return nil }
        for row in rows {
            if let key = row.singles.first(where: { fits($0, head) }) { return entry(row, [key]) }
        }
        return nil
    }

    private struct Row: Sendable { var singles: [Substring]; var pairs: [[Substring]]; var query: String }
    private static func means(_ w: String, _ beginnings: [String]) -> Bool { beginnings.contains { w.hasPrefix($0) } }
    /// Words that do not change the food: ordinary, fresh, boiled, home-made, cow's (milk), black (tea).
    private static let nothing = ["обычн", "прост", "свеж", "варен", "отварн", "домашн", "коров", "крут", "всмятк", "натуральн", "вкусн", "горяч", "холодн", "черн",
                                  "paprast", "sviez", "virt", "namin", "karst", "salt", "juod",
                                  "plain", "fresh", "boiled", "cooked", "regular", "hot", "cold", "homemade", "black", "hard"]
    private static let chicken = ["курин", "vist", "chicken", "hen"]

    /// "keys | what to ask", "-": the catalogue has nothing like it. Beginnings of folded words; "=word" the whole word; "a+b" both words. Checked against the real catalogue.
    private static let rows: [Row] = text.split(separator: "\n").compactMap { line in
        let p = line.split(separator: "|")
        guard p.count == 2 else { return nil }
        let keys = p[0].split(separator: " ").map { $0.split(separator: "+") }
        return Row(singles: keys.filter { $0.count == 1 }.map { $0[0] }, pairs: keys.filter { $0.count > 1 }, query: p[1].trimmingCharacters(in: .whitespaces))
    }
    private static let text = """
    творог+нежирн творог+обезжир liesa+varsk | cottage cheese lowfat
    сырник varskec varsketuk сырок surel | -
    творог =творо творож varsk cottage+cheese | cheese cottage creamed large
    яичк+белок белок+яичн белк+яиц kiausinio+baltym egg+white egg+whites | egg white raw fresh
    желток яичн+желт trynys tryni yolk | egg yolk raw fresh
    перепелин putpel | egg quail whole
    яичниц+яиц омлет+яиц kiausinien+kiausini omlet+kiausini яичниц глазун kiausinien fried+egg fried+eggs scrambled+egg scrambled+eggs | egg whole cooked fried
    омлет omlet omelet omelette | egg whole cooked omelet
    =яиц яицо яица яицу яицом яицам яичк яичек kiausin =egg =eggs | egg whole raw fresh
    моцарел mocarel | cheese mozzarella whole milk
    пармезан parmezan | cheese parmesan hard
    фет feta fetos | cheese feta
    брынз brinz | cheese feta
    плавлен+сыр lydyt+sur | cheese pasteurized process american
    =сыр =сыра =сыру =сыром =сыре =сыры =suris =surio =suriu =suri =suriai =cheese | cheese gouda
    сливк grietinel | cream fluid light coffee cream
    сметан grietin sour+cream | cream sour cultured
    сливочн+масл =масло =масла =маслом =маслу =sviestas =sviesto =sviestu =sviesta =butter | butter salted
    подсолнечн+масл saulegraz+aliej растительн+масл =aliejus =aliejaus =aliejumi =oil | oil sunflower linoleic
    оливков+масл alyvuog+aliej olive+oil | oil olive salad cooking
    арахисов+паст арахисов+масл zemes+sviest riesut+sviest peanut+butter | peanut butter smooth salt
    мороженн морожен =ledai =ledu =ledus ice+cream | ice creams vanilla
    сгущ kondensuot | milk canned condensed sweetened
    ряженк простокваш ragut+pien rugusis rugpien кефир kefyr kefir | kefir lowfat plain
    айран аиран airan пахт pasuk | milk buttermilk fluid
    греческ+иогурт graikisk+jogurt greek+yogurt greek+yoghurt | yogurt greek plain whole milk
    иогурт jogurt =yogurt =yoghurt | yogurt plain whole milk
    овсян+молок avizu+pien aviz+pien oat+milk | oat milk unsweetened
    миндальн+молок migdol+pien almond+milk | almond milk unsweetened
    =молоко =молока =молоку =молоком =pienas =pieno =pienu =piena =milk | milk whole 3.25% milkfat
    протеин baltym+milt baltym+gerim protein+powder whey | whey protein powder

    жарен+картош жарен+картоф kept+bulv | potatoes hash brown home prepared
    картошк+фри картофел+фри =фри =fri =gruzdintos =fries french+fries | potatoes french fried
    картоф+пюр картош+пюр bulv+kos =пюре mashed+potato mashed+potatoes | potatoes mashed home prepared
    драник blynai+bulvin bulvin+blyn | potato pancakes
    картош картофелин картофел bulv =potato =potatoes | potatoes boiled cooked without skin
    морков morkyt =morka =morkos =morku =morkas =carrot =carrots | carrots raw
    чеснок cesnak | garlic raw
    =лук =лука =луком =луку =svogunas =svoguno =svogunu =svogunai svogun =onion =onions | onions raw
    солен+огур маринован+огур raugint+agurk marinuot+agurk | pickles cucumber dill
    огур agurk =cucumber =cucumbers | cucumber with peel raw
    черр+помид черри vysnin+pomidor | tomatoes grape raw
    томат помидор pomidor =tomato =tomatoes | tomatoes red ripe raw
    =перец =перца =перцы перц paprik bell+pepper | peppers sweet red raw
    авокад avokad =avocado =avocados | avocados raw all commercial
    квашен+капуст raugint+kopust | sauerkraut canned
    пекинск+капуст pekin+kopust | cabbage chinese pe-tsai raw
    цветн+капуст ziedin+kopust kalafior | cauliflower raw
    брюссел+капуст briusel+kopust | brussels sprouts cooked
    капуст kopust =cabbage | cabbage raw
    свекл бурак burok | beets cooked boiled
    кабачк cukin | squash summer zucchini cooked
    баклажан baklazan | eggplant cooked boiled
    тыкв moliug | pumpkin cooked boiled
    брокол brokol =broccoli | broccoli cooked boiled
    кукуруз kukuruz =corn | corn sweet yellow cooked
    фасол pupel =beans | beans kidney red cooked boiled
    чечевиц lesi lesiu =lentils | lentils cooked boiled
    =нут =нута avinzirn =chickpeas | chickpeas cooked boiled
    горошек горох горошк zirn zirnel =peas | peas green cooked boiled
    шампиньон гриб gryb pievagryb =mushroom =mushrooms | mushrooms white raw
    оливк маслин alyvuog | olives ripe canned
    шпинат spinat =spinach | spinach raw
    салатн+лист =salotos листов+салат =lettuce | lettuce green leaf raw
    укроп krap | dill weed fresh
    петрушк petrazol | parsley fresh
    редис ridik | radishes raw
    сельдере salier | celery raw

    яблок obuol =apple =apples | apples raw with skin
    груш kriaus =pear =pears | pears raw
    банан banan =banana =bananas | bananas raw
    мандарин mandarin | tangerines raw
    апельсин apelsin =orange =oranges | oranges raw all commercial
    грейпфрут greipfrut | grapefruit raw pink red
    =лимон =лимона =лимону =лимоном =лимоне =лимоны =лимонов citrin =lemon =lemons | lemons raw without peel
    лаим | limes raw
    киви kivi kiwi =kiwi =kiwis | kiwifruit green raw
    нектарин nektarin | nectarines raw
    персик persik =peach =peaches | peaches yellow raw
    абрикос abrikos | apricots raw
    чернослив dziovint+slyv | plums dried prunes uncooked
    =слива =сливы =слив =сливу slyv =plum =plums | plums raw
    виноград vynuog =grape =grapes | grapes red green raw
    клубник земляник brask =strawberry =strawberries | strawberries raw
    черешн tresn =cherry =cherries | cherries sweet raw
    вишн vysn | cherries sour red raw
    малин aviet =raspberry =raspberries | raspberries raw
    голубик черник mely silaug =blueberry =blueberries | blueberries raw
    ежевик gervuog | blackberries raw
    клюкв spanguol | cranberries raw
    смородин serbent | currants red white raw
    крыжовник agrast | gooseberries raw
    арбуз arbuz =watermelon | watermelon raw
    дын melion | melons cantaloupe raw
    ананас ananas =pineapple | pineapple raw all
    манго mango =mango =mangos =mangoes | mangos raw
    хурм persimon | persimmons raw
    гранат granat | pomegranates raw
    финик datul | dates medjool
    кураг dziovint+abrikos | apricots dried sulfured uncooked
    изюм razin =raisins | raisins seedless

    миндал migdol =almond =almonds | nuts almonds
    фундук lazdyn =hazelnut =hazelnuts | nuts hazelnuts filberts
    кешью anakard =cashew =cashews | nuts cashew raw
    арахис zemes+riesut =peanut =peanuts | peanuts raw
    грецк graikin =walnut =walnuts | nuts walnuts english
    фисташ pistac | nuts pistachio raw
    кедров kedro kedru | nuts pine dried
    семечк семечек saulegraz | seeds sunflower kernels dried
    чиа ispanisk+salavij | seeds chia dried
    льнян linu semen+sem | seeds flaxseed
    =орехи =орехов =орех =орехами =riesutai =riesutu =riesutais =nuts | nuts mixed dry roasted

    гамбургер бургер mesain =burger =hamburger =burgers | hamburger single patty condiments
    чизбургер =cheeseburger | cheeseburger single patty
    хот+дог desrain hot+dog =hotdog | hotdog fast food
    пицц =pica =picos =picu =pice =pizza | pizza cheese topping regular crust
    суши =роллы =ролл =роллов susi =sushi | sushi
    лаваш lavas tortilij | bread pita white enriched
    круассан круасан kruasan ragel =croissant =croissants | croissants butter
    булоч =булка =булки =булку bandel | rolls dinner plain
    хлебц trapuc | crispbread rye
    =батон =батона =батону =батоном =батоне =batonas =batono =batona =batonu =baton =bread white+bread | bread white commercial
    ржан+хлеб черн+хлеб rugin+duon juod+duon | bread rye
    цельнозерн+хлеб viso+duon wholemeal+bread wholewheat+bread brown+bread | bread whole-wheat commercial
    бел+хлеб balt+duon | bread white commercial
    хлеб =duona =duonos =duonai =duonu | bread rye
    тост skrebut =toast | bread white toasted
    сухар dziuves | bread crumbs dry plain
    блин олад blyn =pancake =pancakes | pancakes plain prepared recipe
    вафл vafl =waffle =waffles | waffles plain
    печенье печеню sausain =cookie =cookies =biscuit =biscuits | cookies butter commercially prepared
    пряник meduol | cookies gingersnaps
    кекс маффин keksiuk muffin | muffins blueberry commercially
    пирожн pyragait | cake white frosting
    яблочн+пирог obuoli+pyrag шарлотк | pie apple commercially
    =торт =торта =тортом =tortas =torto tort =cake | cake chocolate frosting commercially
    темн+шоколад черн+шоколад горьк+шоколад juod+sokolad dark+chocolate | chocolate dark 70-85% cacao
    молочн+шоколад pienin+sokolad шоколад sokolad =chocolate milk+chocolate | milk chocolate candies
    мармелад marmelad | candies gumdrops jelly
    зефир zefyr | marshmallows
    халв chalv | halavah plain
    чипс traskuc =chips =crisps | potato chips plain salted
    попкорн spragesi =popcorn | popcorn air-popped

    кукурузн+хлоп kukuruz+dribsn corn+flakes =cornflakes | cereals corn flakes
    мюсл musli гранол granol =granola | granola homemade
    овсян+каш овсянк+молок aviz+kos =овсянка =овсянку =овсянкои =овсянки =овсяноц =avizine =avizines =oatmeal =porridge | cereals oats cooked water
    овсян+хлоп aviz =oats rolled+oats | oats rolled
    гречнев =греч гречк grik =buckwheat | buckwheat groats roasted cooked
    бел+рис balt+ryz white+rice =рис =риса =рисом рисов ryz =rice | rice white long-grain regular cooked
    перлов perlin kruop | barley pearled cooked
    пшен soru =soros | millet cooked
    манн+каш манк man+kos =манн | cereals farina cooked water
    булгур bulgur | bulgur cooked
    кускус kuskus =couscous | couscous cooked
    киноа kinva boliv+baland =quinoa | quinoa cooked
    лапш makaron макарон паст спагет вермишел spagec =pasta =spaghetti =macaroni =noodles | pasta cooked enriched
    мука муки муку мукои milt | wheat flour white all-purpose enriched
    отруб selen | wheat bran crude

    вареник virtin | dumpling potato cheese-filled
    лазан lazan =lasagna =lasagne | lasagna meat
    котлет тефтел kotlet фрикадел kukul =meatball =meatballs | meatballs italian style
    наггетс nuget nagets =nuggets chicken+nuggets | chicken nuggets
    сосис desrel сардел sardel =frankfurter =frankfurters | frankfurter meat
    =салями salami | salami cooked beef pork
    колбас =desra =desros =desru | bologna beef pork
    ветчин kumpi =ham | ham sliced regular
    бекон sonin =bacon | pork cured bacon cooked
    =сало =сала =саламом lasin | pork fat raw backfat
    шашлык saslyk | pork shoulder cooked roasted
    стеик steik =steak beef+steak | beef steak grilled
    отбивн karbonad | pork loin chops cooked broiled
    куриц+груд курин+груд vistien+krutinel =грудка =грудки =грудку krutinel chicken+breast chicken+breasts | chicken breast meat only cooked roasted
    окорочок окорочк бедр blauzdel slaunel | chicken dark meat thigh cooked roasted
    крылыш крылышк sparnel | chicken wing cooked roasted
    индеик kalakut =turkey turkey+breast | turkey breast cooked roasted
    кури курин =куриц vistien =vista =vistos =chicken | chicken broilers meat only cooked roasted
    утк antien | duck meat only cooked roasted
    фарш =mesa+malt malt+mes farsas ground+beef minced+beef beef+mince | ground beef 80% lean cooked
    говядин говяж jautien =beef | beef round cooked roasted lean
    баранин avien | lamb cooked roasted
    телятин versien | veal cooked lean
    свинин =свиная kiaulien мяс =mesa =mesos =mesu =pork | pork loin cooked roasted lean
    печень =печени kepen | beef liver cooked
    паштет pasteta pastet | pate liver
    селедк сельд silk | herring atlantic pickled
    тунц tunas =tuno =tuna | tuna light canned water drained
    шпрот sprot | sardine canned oil
    скумбри skumbr | mackerel atlantic raw
    семг лосос lasis =lasisa =salmon | salmon atlantic farmed cooked
    форел upetak | trout rainbow farmed cooked
    треск menk =fish =cod | cod atlantic cooked
    рыб хек минта =zuvis =zuvies =zuvi zuvien | cod atlantic cooked
    креветк krevet =shrimp =shrimps =prawn =prawns | shrimp cooked moist
    краб+палоч krab+lazdel | crab surimi
    икра икры ikru =ikrai =caviar | caviar black red granular
    тофу =tofu | tofu firm raw

    курин+суп куриц+суп vistien+sriub vistien+sultin chicken+soup | soup chicken noodle prepared water
    грибн+суп gryb+sriub | soup mushroom prepared water
    томатн+суп pomidor+sriub tomato+soup | soup tomato prepared water
    горохов+суп zirni+sriub | soup pea prepared water
    =суп =супа =супом =супы sriub =щи =щеи =soup vegetable+soup | soup vegetable beef prepared water
    бульон sultin | soup chicken broth prepared water
    оливье balt+misrain potato+salad | potato salad
    рагу трошк troskin гуляш gulias | beef stew canned

    маионез majonez =mayo =mayonnaise | mayonnaise regular
    кетчуп kecup =ketchup | catsup
    горчиц garstyc =mustard | mustard prepared yellow
    соев+соус sojos+padaz | soy sauce made
    хумус humus =hummus | hummus commercial
    =мед =меда =меду =медом med medaus =medus =honey | honey
    варень джем повидл uogien dzem =jam | jams and preserves
    сахар cukr =sugar | sugars granulated
    =соль =соли =солью =druska =druskos | salt table

    эспрессо espress =espresso | beverages coffee brewed espresso
    кофе kava =kavos =kavu =coffee | beverages coffee brewed tap water
    зелен+чаи zali+arbat green+tea | tea green brewed
    чаи arbat =tea | beverages tea black brewed
    пиво пива пивом alu =alaus =beer =beers | beer regular all
    красн+вин raudon+vyn red+wine | wine table red
    бел+вин balt+vyn white+wine | wine table white
    =вино =вина =вином vyn шампанск sampan =wine | wine table all
    водк degtin коньяк виски brend viski =vodka =whisky =whiskey | distilled gin rum vodka whiskey 80
    =кола =колы =колу кока+кол coca+col лимонад limonad =cola =coke | beverages carbonated cola regular
    апельсинов+сок apelsin+sul orange+juice | orange juice raw
    яблочн+сок obuoli+sul =сок =сока =соком =sultys =sulciu apple+juice =juice | apple juice canned bottled unsweetened
    томатн+сок pomidor+sul | tomato juice canned
    =вода =воды =воду =водои vand минералк mineralin =water | beverages water tap
    смузи glotnut =smoothie | fruit smoothie
    """
}
