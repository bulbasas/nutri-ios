# NutriKit

Вся логика приложения nutri для iPhone без интерфейса. Только Foundation, без сторонних зависимостей. iOS 18+. Пакет собран в режиме Swift 6, приложение в режиме Swift 5 подключает его как обычно: режим языка задаётся для каждого модуля отдельно.

Договор по API — типы в `Sources/NutriKit/API` и ответы сервера в `Tests/NutriKitTests/Fixtures`. Эталон расчётов — сервер.

## Сборка и тесты без Mac

```sh
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD/ios-app/NutriKit:/src" -v nutrikit-build:/build -w /src swift:6.0 swift test --scratch-path /build
```

## Что готово

| Часть | Состояние |
|---|---|
| Модели, клиент API, вход, кэш, очередь, снимок виджета, расчёты | готово, имена окончательные |
| Apple Health: `HealthFoodSample`, `HealthWeightSample`, `HealthWriter`, `HealthPlan`, `store.updateHealth` | готово |
| Типы для системного слоя: `OCRLine`, `TextRecognizer`, `PhraseInterpretation`, `PhraseModelState`, `PhraseInterpreter` | готово, поля окончательные |
| Фраза: `PhraseParser`, `findFoods`, `FoodLogDraft(_:language:)` | готово |
| Этикетка: `LabelParser`, `LabelReading` | готово; на снимках с настоящего iPhone ещё не проверено |

Имена в этом файле не меняются. Если понадобится новое, оно добавится рядом.

## Запуск приложения

```swift
import NutriKit

// Один объект на всё приложение.
let session = NutriSession(
    configuration: .init(
        baseURL: serverURL,                                   // без /api/v1
        app: AppInfo(version: "1.0.0", build: "12", system: "iOS 18.1"),
        language: AppLanguage(preferred: Locale.preferredLanguages)),
    tokens: KeychainTokenStore(),                             // своя реализация TokenStore
    storage: try LocalStorage(root: applicationSupport.appending(path: "diary")),
    snapshots: SnapshotStore(folder: appGroupFolder))

try await session.restore()                                   // открывает последний аккаунт с диска, без сети
for await state in await session.states() { … }               // сначала текущее состояние, затем каждое новое
```

`SessionState`:

| Значение | Экран |
|---|---|
| `.signedOut` | вход |
| `.expired` | вход со строкой «Сессия закончилась»; дневник и очередь на телефоне целы |
| `.consentRequired(Me)` | согласия; `me.consentReason`: `.firstTime`, `.textsChanged`, `.revoked` |
| `.ready(Me)` | дневник; `await session.store` уже открыт |

`restore()` бросает ошибку в двух случаях: токен сейчас не прочитать (`tokenUnavailable`, телефон заблокирован) или на телефоне ещё ничего нет и нет сети. Это не выход из аккаунта: повторить позже через `refreshProfile()`. После `restore()` вызовите `refreshProfile()` в фоне, чтобы обновить профиль.

Перед входом: `let config = try await session.api.config()`. Показывать Apple и Google только при `config.apple` и `config.google`, просить обновление при `config.requiresUpdate(appVersion:)`.

## Вход

```swift
try await session.signIn(email: email, password: password)

// Apple
let nonce = AppleNonce()
request.nonce = nonce.hashed
if let c = AppleCredential(identityToken: result.identityToken, nonce: nonce, authorizationCode: result.authorizationCode) {
    try await session.signInWithApple(c)
}

// Google: ASWebAuthenticationSession, callbackURLScheme = AuthCallback.scheme
let page = await session.beginGoogleSignIn()
try await session.finishGoogleSignIn(callback: returnedURL)   // «Отмена» оставляет прежнее состояние

// Привязать Google к открытому аккаунту: только если config.linksGoogle (сервер 0.6.0 и новее). Отвязать: session.api.unlinkGoogle()
let page = await session.beginGoogleLink()
if try await session.finishGoogleLink(callback: returnedURL) { try await session.refreshProfile() }   // false — «Отмена»

try await session.giveConsent(ConsentMarks(adult: true, terms: true, health: true), language: .ru, timeZone: .current)
```

Часовой пояс уходит на сервер только с первым согласием в жизни аккаунта; при повторном (новые условия, отозванное согласие) пояс остаётся тем, который выбрал человек.

Отказ во входе приходит как `APIError` с кодом `.notInvited`, `.accountExists` (с этой почтой уже есть аккаунт со своим способом входа: предложить войти как раньше, попытку не повторять), `.emailUnverified`, `.expired`, `.failed`, `.full`, `.tooMany`, `.disabled`, `.badCredentials`, `.tooManyAttempts`, `.accountDisabled`.

Если токен сохранён, а профиль не загрузился из-за сети, вход бросит ошибку; достаточно повторить `refreshProfile()`.

Ещё у `NutriSession`: `setPassword(linkToken:password:)`, `updateProfile(_:)`, `revokeHealthConsent()`, `deleteAccount()`, `signOut()`. Выход и удаление стирают на телефоне всё, включая неотправленное: перед выходом проверьте `await session.unsentChanges` и предупредите. Удаление без сети бросает ошибку и ничего не стирает.

`endSession()` — когда способ входа исчез сам (человек отключил nutri в настройках Apple ID): сначала отправляет очередь; если всё ушло, работает как `signOut()`, иначе остаётся `.expired`, и изменения ждут следующего входа.

Ссылки сервиса: `AppLink(url, host:)` → `.welcome(token:)`, `.recipe(id:)`.

## Дневник: `DiaryStore`

`await session.store` (nil до согласия и после выхода). Порядок на экране: показать `day()`, затем `refreshDay()`; менять через `add`, `update`, `delete`, `restore`; после изменения вызвать `sync()`; слушать `changes()` и перечитывать.

```swift
let store = await session.store!
var shown = await store.day()                                 // nil = сегодня; с диска, сразу
shown = try await store.refreshDay()                          // с сервера

try await store.add([.food(food, grams: 180, date: shown.day.date, meal: await store.currentMeal)])
try await store.update(entry, EntryChange(grams: 200))
try await store.update(entry, EntryChange(meal: .dinner, date: yesterday, note: .clear))
try await store.delete(entry)
try await store.restore(entry)                                // «Отменить», и до отправки, и после
await store.sync()

for await change in await store.changes() {
    switch change {
    case .day(let date): …
    case .queue: …                                            // pendingCount, rejected
    case .recentFoods, .recipes, .progress: …
    case .snapshot: WidgetCenter.shared.reloadAllTimelines()  // файл для виджета уже записан
    }
}
```

`add`, `update`, `delete`, `restore`, `logWeight`, `deleteWeight`, `createFood` работают без сети и возвращаются сразу: изменение уже на диске. `DayState`:

- `day: DiaryDay`: ответ сервера с наложенной очередью, итоги пересчитаны;
- `loadedAt`: когда день загружен; `nil` означает «Этот день не загружен», а не «ничего не съедено»;
- `pendingEntryIDs`: записи с пометкой «ждёт сети»;
- `rejected: [RejectedOperation]`: «Не сохранено» (`entry`, `error`, `id`); в итоги не входят. Действия: `retryRejected(id)`, `discardRejected(id)`.

`sync()` вызывайте после изменения, при возврате в приложение и при появлении сети. Итог `SyncOutcome`: `.done`, `.offline`, `.signInRequired`, `.consentRequired`, `.postponed(APIError)`. Ни в одном случае очередь не теряется.

Новая запись, `NewEntry`:

```swift
.food(food, grams: 150, date:, meal:, source: .barcode)       // граммы: food.startAmount(.app), выбор: food.portionChoices(.app), кнопка «+»: food.quickAmount(.app)
.recipe(recipe, servings: 1.5, date:, meal:)
.recipe(recipe, grams: 320, date:, meal:)
.quick(name: "Обед", kcal: 600, protein: nil, date:, meal:)   // неизвестное не передаём
.again(name:, foodID:, recipeID:, grams:, nutrients:, micros:, isEstimated:, date:, meal:)  // прошлая еда ещё раз: продукт и рецепт по id, свободная запись со всем, что знает, и витаминами
```

Без сети недоступны (повтор удвоил бы запись): `copyMeal(_:from:to:as:)`, `addExercise`, `deleteExercise`, `setGoals`, `updateFood`, `deleteFood`.

Остальное в `DiaryStore`:

| Из кэша, сразу | С сервера |
|---|---|
| `recentFoods()` | `refreshRecentFoods()` |
| `recipes()`, `recipe(id:)` | `refreshRecipes()`, `refreshRecipe(id:)` |
| `progress()`, `pendingWeights` | `refreshProgress()` |
| `stats(days:)`, `series(_:_:)` | `refreshStats(days:)`, `refreshSeries(_:_:)` |
| `knownFood(barcode:)`, `knownFoods(matching:)` | `food(barcode:)`, `searchFoods(_:)` (сами берут запас с телефона; `isFromPhone` — показать строку «Общая база доступна при подключении») |

`Cached` хранит `value` и `savedAt`. Ещё есть `today`, `currentMeal`, `hour` по часам профиля и `recoveredQueue`: файл очереди был повреждён, последнее изменение могло пропасть.

**Графики без сети.** `await store.stats(days: 7)` и `await store.series(.weight, .days(90))` отдают `Cached` с прошлого раза, у каждого периода свой. Если обновить не удалось, рядом с графиком пишется «как было в …» по `savedAt`. Дни после `stats.to` в таком ответе не загружены: это не «ничего не съедено». Отправленный вес сразу попадает в сохранённый график; `trend` у этой и следующих точек `nil`, пока график не обновится с сервера. Об обновлении графиков `changes()` не сообщает.

**Рецепты** (нужна сеть):

```swift
let recipeID = LocalID.make()                                 // один раз на открытый редактор, хранить в @State
let saved = try await store.createRecipe(draft, id: recipeID) // повтор с тем же id не создаёт второй рецепт
try await store.deleteRecipe(id: recipe.id)                   // сразу убирает и из recipes(), и из recipe(id:)
```

После обоих `refreshRecipes()` не нужен: список на телефоне уже новый, придёт `.recipes`. Дальше показывайте `saved.id`: сервер до 0.6.0 поле `id` не знает и даёт свой номер. На таком сервере повтор сначала ищет уже созданный рецепт по названию, порциям и весу. Если между попытками рецепт изменили, на сервер уйдёт новая версия.

Фото к записи: `let id = try await session.api.uploadPhoto(jpeg)`, затем `EntryChange(photoID: .set(id))`. Показ: `session.api.photo(id:)`. Фото, ни к чему не прикреплённое трое суток, сервер удаляет. Если запись или правка ушла из очереди с таким фото, она сама отправится ещё раз без него; правка, в которой было только фото, попадёт в `rejected`.

**Витамины и минералы** (сервер с 0.6.0; `similar` с 0.7.0). `refreshDay` и `refreshStats` просят их всегда, старый сервер их не шлёт, тогда всё ниже `nil`:

- `day.nutrients`, `day.norms`, `day.nutrientsComing` (сервер прямо сейчас подбирает витамины: перечитать день через несколько секунд), `entry.micros`, `entry.similar`, `entry.dataSource`; `stats.nutrients`, `stats.norms`; `food.similar`;
- `try await store.nutrientCatalogue()`: названия, единицы и группы; раз в сутки с сервера, без сети прошлые; `not_found` означает сервер без витаминов;
- `NutrientTable(catalogue, day: day)` или `(catalogue, stats: stats)`: `main`, `reachedCount`, `furthest`, `below`, `unknown`, `others`; строка `NutrientRow`: `value`, `percent`, `isLowerBound` («≥»), `isBlank`, `excess`, `sources(in: day.entries)`; `NutrientOrigin.parts(of: day.entries)`: «Откуда цифры»;
- числа: `NumberText.app.significant(v)`, `.like(v, norm:)`, `.percent(p)`;
- карточка продукта: `session.api.foodDetails(id:)` → `FoodDetails` (`food`, `micros` на 100 г, `score: FoodScore`, `source: FoodSourceInfo`, `dataSource`, `sourceID`, `sourceLine`); `refuseSimilar(foodID:)` — «не похоже» для своего продукта; у рецепта из `recipe(id:)` — `score`, `micros`, `microsPartial` («≥», с долей калорий), `similar`;
- `try await store.norms()`: нормы профиля, без сети прошлые; `FoodComposition(catalogue, per100:grams:norms:)` и `(catalogue, recipe:norms:)` — состав количества по группам; `FoodLevel.lines(...)` — состав словами для сервера без оценки;
- «Чем закрыть пробелы»: `session.api.gaps()` → `GapsSources` (`day` с нутриентами, `past` — обеды, ужины и перекусы 27 дней с витаминами записей, `recipes` — свои рецепты, порция которых помещается в остаток). Только с сетью, не кэшируется.

Суммы считает сервер. В ответе на изменение их нет: на экране остаются прежние, после отправки очереди `sync()` сам перечитывает день. Правила те же, что в `Nutrients.tsx`: `NutrientTests` сверяет их с результатом функций сайта на тех же ответах сервера (`Fixtures/nutrients_web.json`).

## Остальной API: `session.api`

Рецепты: `updateRecipe(id:_:)`, `setRecipePhoto(id:photoID:)` (после них вызвать `store.refreshRecipes()`); создание и удаление — через `store`, см. выше; черновик `RecipeDraft(recipe)` (`caloriesPerServing`, `ingredientGrams`, `canSave`).
Графики — через `store`, см. выше. Цели: `calculateGoals(GoalCalculation(profile:weightKg:weeklyRatePercent:))`.
Подключения ИИ: `connections()`, `revokeConnection(id:)`, `createKey(name:canWrite:)`, `auditLog()`.
Аккаунт: `exportData()`, `changePassword(current:new:)`, `linkApple(_:)`, `unlinkApple()`.
ИИ сервера (только при `me.aiEnabled`): `analyzeMeal(_:note:)`, `analyzeLabel(_:)`, `analyzeText(_:)` → `AIAnalysis`: `.meal(FoodLogDraft)` или `.label(AILabel)`.

Ошибки: `APIError(status, code, message)`. `isConnection` — нет пригодного ответа. `code` сравнивают через `==`; незнакомые коды сервера сохраняются как есть, тогда показывать `message`.

## Правила показа

Неизвестное — `nil`, никогда не 0.

```swift
let n = NumberText(.ru)
n(nil)                                        // «—»
n(1234.5, digits: 1)                          // «1 234,5»
n.total(day.totals.kcal, isIncomplete: day.isIncomplete(.kcal))   // «≥ 1 234»
NumberText.parse("1,5")                       // 1.5; не число или пусто → nil
```

| Нужно | Имя |
|---|---|
| Итоги, остаток, неполнота | `day.totals[.protein]`, `day.remaining?.kcal`, `day.isIncomplete(.kcal)`, `day.mealCalories[.lunch]`, `day.entries(of:)` |
| Линейка дня | `day.scale`: `parts` (всегда четыре: завтрак, обед, ужин, перекус; `kcal == nil` — неизвестно), `aiSpans` (участки ИИ в ккал от начала), `aiKcal` |
| Автор записи и рецепта | `loggedBy` (имя подключения ИИ или `nil`), `createdAt` |
| Строка дня | `day.advice(hour:)` |
| Доля БЖУ в энергии | `day.energyShare(of: .protein)` |
| Обычный диапазон приёма | `NutritionMath.recommendedCalories(for:goalKcal:)` |
| Предпросмотр порции | `NutritionMath.scale(food.per100, quantity: grams)` |
| Проверка своей этикетки | `foodDraft.warnings: [LabelWarning]` |
| Цель ниже 1200 ккал | `goals.isVeryLow` |

Приёмы пищи идут в порядке `Meal.allCases`: `.breakfast`, `.lunch`, `.dinner`, `.snack`.

## Дни и время

`DiaryDate` — день без часового пояса («2026-12-10»): `adding(days:)`, `days(since:)`, `startOfWeek`, `isoWeekday`. В момент его переводят только с явным поясом: `start(in:)`, `moment(hour:minute:in:)`. «Сегодня» берите из `store.today`, а не из `Date()`: день считается по поясу профиля. Когда сутки сменятся: `DiaryClock(timeZoneID:).nextMidnight`.

## Виджет

Виджет читает файл и в сеть не ходит. Запись делает `DiaryStore`, стирание — `NutriSession` (выход, удаление, отзыв согласия).

```swift
let snapshot = SnapshotStore(folder: appGroupFolder).load()
switch DiarySnapshot.content(snapshot, at: entryDate) {
case .today(let s): …         // s.remainingKcal, s.eatenKcal, s.isIncomplete, s.scale, s.updatedAt
case .newDay(let goalKcal): … // после полуночи: вчерашнее за сегодня не выдаём
case .none: …                 // «Откройте nutri»
}
let reload = DiarySnapshot.nextChange(snapshot, after: .now)   // ближайшая полночь дневника
```

`remainingKcal` равен `nil`, если цели нет или калории неизвестны у всех записей. При `isIncomplete` съедено — «≥», остаток — «≤». У белков, жиров и углеводов «≥» ставится по каждому отдельно: `s.isPartial(.protein)`; список — `s.incomplete` (необязательное поле, файл прежнего формата читается).

## Что реализует приложение

`TokenStore` (Keychain, `AfterFirstUnlockThisDeviceOnly`). Если Keychain сейчас недоступен, нужно бросить ошибку; `nil` означает «токена нет». Для превью и тестов есть `MemoryTokenStore`; сеть подменяется через `HTTPTransport`.

## Что реализует системный слой (готово, можно подключать)

| Временное в `Nutri/Platform` | В пакете | Отличия |
|---|---|---|
| `TextLine`, `TextReading` | `OCRLine(text:box:confidence:)`, `TextRecognizer` | поля и метод те же |
| `PhraseItem`, `PhraseDrafting`, `PhraseModelState` | `PhraseInterpretation.Item(name:amount:unit:)`, `PhraseInterpreter`, `PhraseModelState` | `interpret` возвращает `PhraseInterpretation(phrase:items:)` |
| `HealthMeal` | `HealthFoodSample(id:version:name:moment:nutrients:)` | поля те же; ещё `values` (натрий уже посчитан, неизвестного нет, без калорий пусто) и `syncIdentifier` |
| `HealthWeighing` | `HealthWeightSample(id:version:moment:kg:)` | поля те же; ещё `HealthWeightSample(kg:on:timeZone:)` |
| запись в `HealthServing` | `HealthWriter`: `save(_: [HealthFoodSample])`, `deleteMeals(_:)`, `save(_: HealthWeightSample)`, `deleteWeighings(_:)`, `deleteEverything(knowsOfMeals:)` | `HealthServing: HealthWriter` |

## Apple Health

```swift
// После изменения, после sync() и при открытии. Без изменений ничего не делает.
try await store.updateHealth(with: platform.health, since: switchedOnDay)   // день, когда человек включил переключатель
try await session.removeFromHealth(with: platform.health)                   // «Убрать записи nutri из Health»: еда и вес; работает и без открытого дневника
try await platform.health.save(HealthWeightSample(kg: 64.4, on: date, timeZone: zone))   // только вес, введённый в nutri, не из Health
```

Записи дней раньше `since` не добавляются, но записанное раньше исправляется и удаляется. Отказ во время удаления бросает ошибку: «убрано» показывать только после успеха.

Что записано, помнит сам `DiaryStore` (на диске, стирается при выходе). Запись без калорий не пишется, а её прежняя копия убирается. Время еды дневник не знает: берётся время записи, если оно подходит к приёму пищи, иначе 8, 13, 16 или 19 часов, но не позже «сейчас».

## Фраза и этикетка

**Черновик еды** — `FoodLogDraft`, уже в пакете, общий для фразы, фото и ИИ. Экран черновика пишется по нему:
`items[i].name`, `.grams`, `.gramsOrigin` (`.stated`, `.product`, `.typical`, `.ai`, `.edited`, `.missing`), `.needsCheck` («проверьте»; граммы из обычной порции, `.typical`, показывать со знаком ≈ и без пометки ИИ), `.candidates`, `.food`, `.select(_:)`, `.setGrams(_:)`, `.isIncluded`, `.nutrients`, `.problem` (`.noFood`, `.noGrams`, `.unknownCalories`); `draft.totals`, `draft.canLog`, `draft.dayOffset`, `draft.entries(date:meal:)` → в `store.add`.

```swift
// Фраза без ИИ: ru, lt, en. Черновик — локальная переменная: готовый присвоить состоянию экрана.
var draft = PhraseParser.draft(from: "200 г творога, 2 яйца", language: .ru)
let recent = await store.recentFoods()?.value ?? []            // «свой» творог важнее чужого; без сети ищем только среди них
await draft.findFoods(recent: recent) { try await store.searchFoods($0).foods }

// Этикетка
let reading = LabelParser.read(lines)                          // lines: [OCRLine] от TextRecognizer
reading.per100; reading.basis; reading.issues
var food = reading.draft(barcode: code, language: .ru)         // FoodDraft для формы; неизвестное — nil

// Модель Apple на телефоне (только en): добавка, при любом сбое взять PhraseParser
let interpretation = try await platform.phrases.interpret(text, language: .en)
var draft = FoodLogDraft(interpretation, language: .en)
```

`findFoods` ошибок не бросает: чего не нашли или не спросили без сети, остаётся с `problem == .noFood`. Продукт отмечается сам, если понятно, о чём речь; на простое слово («молоко», «egg») берётся обычный продукт каталога. `confidence == .low` (входит в `needsCheck`) — есть другие с тем же названием и заметно другими калориями: рис варёный и сухой, молоко цельное и обезжиренное. Когда сказан вид, которого нет в названии («творог 5 %»), сам ничего не выбирает, только предлагает `candidates`. `select(_:)` — выбор человека, сомнение снимается.

Количество не сказано — берётся обычное и помечается `amount.isAssumed`, граммы `.typical` («проверьте»): «банан» — одна штука, «виноград» и «пельмени» — порция, «миндаль» — горсть, «кофе» — чашка, молоко, сливки, лимон и мёд в чай или кофе — сколько кладут в чашку (30 мл, 15 мл, 7 г, 7 г). Чего не знает таблица — порция найденного продукта, напиток — чашка 200 мл. Мёд и соль сами по себе (в таблице у них только ложки) и продукт, которого нет в таблице и у которого нет порции, просят граммы, как раньше: `problem == .noGrams`.

Часть обычных продуктов берётся из американского каталога USDA; их названия на языке человека отдаёт сервер, в приложении для этого ничего нет.

**Этикетка.** `LabelParser.read` понимает таблицы и сплошной текст на lt, ru, en, de, pl (плюс слова lv и et с тех же упаковок). В `per100` только то, что прочитано уверенно: сомнительное остаётся `nil` и названо в `issues`.

| `LabelReading` | Что показать |
|---|---|
| `per100`, `basis` | значения на 100 г или 100 мл; `basis == nil` — неизвестно на сколько, `per100` пуст |
| `missing` | чего не хватает из калорий и БЖУ: поля, которые человек заполнит сам |
| `upperBounds` | «<0,5 г»: в поле стоит граница, рядом — «меньше» |
| `servingGrams` | вес порции; в `draft` она уже порция продукта |
| `warnings` | те же проверки, что у `FoodDraft.warnings`: не сходится арифметика |
| `.noTable` | таблицы не видно: снять ближе |
| `.basisUnknown` | числа есть, а на сколько граммов — не видно. Спросить: «Это на 100 г или на порцию?» и взять `reading.printed(for: 100)` |
| `.servingWeightUnknown` | есть только «на порцию» без веса. Спросить вес и взять `reading.printed(for: 30)`; для напитка `printed(for: 250, .ml)` |
| `.convertedFromServing(30)` | пересчитано с порции, чуть менее точно |
| `.unclear(.fat)` | на этикетке есть, но число не прочитано уверенно |
| `.energyFromKilojoules`, `.saltFromSodium` | калории получены из кДж, соль — из натрия |

Для `.basisUnknown` и `.servingWeightUnknown` числа лежат в `printed`, в форму сами не попадают. Если `.basisUnknown`, а `printed` пуст, на снимке две колонки без заголовков: нужен новый снимок или ручной ввод.
