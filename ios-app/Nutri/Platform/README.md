# Nutri/Platform: что умеет сам iPhone

Экраны берут всё из одного места и ничего не знают о системных фреймворках:

```swift
@Environment(\.platform) private var platform        // PlatformServices
SomeScreen().environment(\.platform, .preview)       // предпросмотр и тесты: без Keychain, Health, камеры и системных вопросов
```

В приложении ничего подключать не нужно: значение по умолчанию — `.live`. Часть можно подменить: `var p = PlatformServices.preview; p.health = HealthStandIn(access: .denied)`.

Имена протоколов и методов в таблице не меняются.

| `platform.` | Протокол | Что делает |
|---|---|---|
| `tokens` | `TokenStore` (NutriKit) | сессия в Keychain |
| `apple` | `AppleSigningIn` | `signIn() async throws -> AppleSignInResult?`, `revocations() -> AsyncStream<Void>` |
| `google` | `GoogleSigningIn` | `open(_ page: URL) async throws -> URL?` |
| `health` | `HealthServing`: `HealthWriter` (NutriKit) | разрешения, запись, шаги и энергия дня, вес |
| `camera` | `CameraAccessing` | `access`, `request() async -> CameraAccess` |
| `labels` | `TextRecognizer` (NutriKit) | `recognizeText(in: Data) async throws -> [OCRLine]` |
| `phrases` | `PhraseInterpreter` (NutriKit) | `state(for:)`, `interpret(_:language:) -> PhraseInterpretation`: модель Apple на телефоне |
| `reminders` | `ReminderScheduling` | `permission()`, `requestPermission()`, `plan(_:today:)`, `cancelAll()` |
| `network` | `NetworkWatching` | `changes() -> AsyncStream<Bool>` |
| `widgets` | `WidgetReloading` | `reloadWidgets()` |

Отдельно, без протокола: `StorageFolders`, `BackgroundRefresh`, `ReminderCenter`, `AppleAccount`, `SystemLinks`, `Torch`, `PhotoProcessor` и три экрана-обёртки: `BarcodeScannerView`, `CameraCaptureView`, `CameraUnavailableView`.

**Везде:** `nil` от входа значит «человек закрыл окно», это не ошибка. Строка об ошибке не нужна.

## Запуск

```swift
SessionKeychain().forgetAfterReinstall()             // один раз, до NutriSession: Keychain переживает удаление приложения
let session = NutriSession(configuration: …, tokens: platform.tokens, storage: try StorageFolders.diary(), snapshots: StorageFolders.snapshots())
reminderCenter.start { action in … }                 // ReminderCenter держать всё время работы; вызвать в App.init, иначе ответ на уведомление потеряется
```

- Адрес сервера: `Bundle.main.object(forInfoDictionaryKey: "NutriServer")`.
- Виджет читает `StorageFolders.snapshots()?.load()`: этот файл входит в оба таргета. `StorageFolders.shared()` — сама общая папка.
- `for await online in platform.network.changes() where online { await store.sync() }`
- На `StoreChange.snapshot` вызвать `platform.widgets.reloadWidgets()`.

## Вход

```swift
// Своя кнопка
if let r = try await platform.apple.signIn() { try await session.signInWithApple(r.credential); try? AppleAccount.remember(r.userID) }

// SignInWithAppleButton(.continue): новый nonce на каждое нажатие
onRequest:    { nonce = AppleNonce(); AppleSignIn.prepare($0, nonce: nonce) }
onCompletion: { if let r = try AppleSignIn.result(of: $0, nonce: nonce) { … } }

// Google
if let back = try await platform.google.open(await session.beginGoogleSignIn()) { try await session.finishGoogleSignIn(callback: back) }
```

- `credential` отправлять сразу: токен одноразовый, код Apple живёт 5 минут. Код передаётся всегда.
- Привязка Apple в профиле: тот же `signIn()` и `session.api.linkApple(r.credential)`, но **без** `AppleAccount.remember`.
- Отзыв входа через Apple — одно событие: `for await _ in platform.apple.revocations() { … }`, дальше `session.endSession()`: неотправленное не стирается. Слушать всё время работы. Поток сам проверяет состояние при запуске и после каждого `credentialRevokedNotification`, отдельный вызов `AppleAccount.isRevoked()` не нужен. У замены для предпросмотра событий нет.
- При любом выходе и входе другим способом: `try? AppleAccount.forget()`.

## Камера, штрихкод, фото

```swift
switch BarcodeScannerState.current(platform.camera.access) {
case .ready:            BarcodeScannerView(isScanning: !isSheetOpen) { code in … }   // 8 или 13 цифр, контрольная проверена
case .needsCamera:      // await platform.camera.request(), затем спросить состояние снова
case .unsupported:      // сразу поле для цифр (и симулятор)
case .noCamera(let a):  CameraUnavailableView(access: a) { поле для цифр }          // сама показывает «Открыть Настройки»
}
```

- Рамку и кнопки рисует экран поверх. `Torch.isAvailable`, `Torch.set(_:)` — фонарик; показывать то, что вернул `set`.
- Код, набранный руками: `RetailCode.checked(_:)` → `nil`, если цифры с ошибкой. 12 цифр (UPC-A) он сам превращает в 13.
- Снимок: `CameraCaptureView { data in … }` (готовый JPEG или `nil`).
- Из медиатеки: `PhotosPicker`, затем `try await item.preparedPhoto()`. Разрешение не нужно.
- Всё, что уходит на сервер, уже 1600 px по длинной стороне, JPEG, без места, даты и модели телефона.

## Этикетка: снимок → строки → черновик

```swift
// 1. Снимок крупнее обычного: мелкий текст. На сервер он не уходит.
CameraCaptureView(maxSide: PhotoProcessor.readingSide) { photo in … }      // или item.preparedPhoto(maxSide: PhotoProcessor.readingSide)

// 2. Строки. Секунда-две, главный поток не держит.
let lines = try await platform.labels.recognizeText(in: photo)             // [OCRLine]; пусто — на снимке нет читаемого текста

// 3. Разбор и черновик. LabelParser и LabelReading в NutriKit пока пишутся, имена окончательные.
let reading = LabelParser.read(lines)                                      // reading.issues — что показать человеку
var draft = reading.draft(barcode: code)                                   // FoodDraft для формы; code — из сканера или nil

// 4. Человек проверил форму: draft.warnings, draft.canSave. Неизвестное остаётся пустым, не 0.
let food = try await store.createFood(draft)                               // работает без сети
try await store.add([.food(food, grams: grams, date: date, meal: meal, source: .manual)])
await store.sync()
```

Литовского языка у распознавания нет, буквы с хвостиками могут потеряться: это учитывает разбор. `source: .aiLabel` не ставить: ИИ здесь не участвует.

## Фраза

Главный путь — `PhraseParser`: он работает на любом iPhone, без сети и на всех трёх языках. Модель Apple — добавка: **русского и литовского она не знает**.

```swift
var draft = PhraseParser.draft(from: text, language: language)             // FoodLogDraft, сразу
if platform.phrases.state(for: language) == .ready, let better = try? await platform.phrases.interpret(text, language: language) {
    draft = FoodLogDraft(better, language: language)
}
await draft.findFoods { try await store.searchFoods($0).foods }

// Человек проверил: draft.items[i].needsCheck, .problem, .select(_:), .setGrams(_:)
// «вчера» во фразе: date = today.adding(days: draft.dayOffset ?? 0)
if draft.canLog { try await store.add(draft.entries(date: date, meal: meal)); await store.sync() }
```

- Сбой модели — `PhraseFailure`; человеку о нём не говорить, остаётся разбор `PhraseParser`. Количество, которого нет в самой фразе, отбрасывается.
- Плитка «Фразой» видна всегда, от `state(for:)` не зависит. `.turnedOff` и `.notReady` можно объяснить в Профиле.

## Apple Health

**Включение** (Профиль). Системный лист показывать, только когда человек сам включил переключатель.

```swift
try await platform.health.requestAccess(write: [.food], read: [])          // вернулось без ошибки — ещё не «разрешили»
switch platform.health.writeAccess(.food) {
case .allowed, .partial: since = await store.today                         // сохранить день: раньше него ничего не пишем
case .denied:            …                                                 // «Доступ закрыт в Настройках», SystemLinks.healthApp
case .notAsked:          …                                                 // лист закрыли без ответа: переключатель обратно
}
```

**Еда.** Один и тот же вызов после записи, правки, переноса, удаления и «Вернуть»:

```swift
try await store.add([.food(food, grams: 180, date: date, meal: .lunch)])   // новая запись
try await store.update(entry, EntryChange(grams: 200))                     // или правка
try await store.delete(entry)                                              // или удаление
await store.sync()
try await store.updateHealth(with: platform.health, since: since)          // сам найдёт, что добавить, заменить и убрать
```

- Вызывать ещё при открытии приложения и в фоновом обновлении: так в Health попадают записи Claude и сайта. Без изменений он ничего не делает.
- `platform.health.save(_: [HealthFoodSample])` и `deleteMeals` самим **не вызывать**: тогда `DiaryStore` не узнает о записанном.
- «Убрать записи nutri из Health»: `try await app.removeFromHealth()`. Удаляет всё, что записал nutri, по источнику, а не по списку: еду и вес, в том числе от прежней установки. Предлагается при выходе и при удалении аккаунта. Если доступ на запись закрыт, бросает `.notAllowed`: Health не даёт удалить.
- Выключили переключатель: просто больше не вызывать.

**Вес.** Только введённый в nutri; пришедший из Health обратно не писать.

```swift
try await store.logWeight(64.4, on: date)                                  // и новый вес, и исправленный: один на день
try await platform.health.save(HealthWeightSample(kg: 64.4, on: date, timeZone: me.user.timeZone))

try await store.deleteWeight(on: date)
try await platform.health.deleteWeighings([date.description])
```

**Ошибки** `HealthFailure`: `.notAvailable`; `.notAllowed` — запись или удаление запрещены в Настройках, дневник при этом цел; `.locked` — телефон заблокирован, повторить при следующем открытии.

**Чтение**
- Отказ не виден: писать «нет данных», никогда «нет доступа». `nil` в `HealthActivity` — неизвестно, не 0.
- `activity(on:in:)` — шаги и активная энергия дня. Только для экрана, на сервер не отправлять.
- `weights(since:after:)` — сначала всё новое, затем изменения, пока цикл идёт. `anchor` сохранять после обработки. Свои записи nutri уже убраны.

## Напоминания

`ReminderSettings` (`Codable`) хранит приложение, например в `UserDefaults`. Всё выключено по умолчанию.

```swift
await platform.reminders.plan(settings, today: ReminderToday(day: await store.today, loggedMeals: meals, hasWeight: weighed))
```

Вызывать после смены настроек, после каждой записи или удаления, при открытии и из фонового обновления. Вызов дёшев и ничего не показывает дважды. План — на 14 дней вперёд: если приложение столько не открывали, напоминания сами прекращаются.

Ответы приходят в `ReminderCenter`: `.log(Meal)`, `.scan(Meal)`, `.weigh`.

## Фоновое обновление

```swift
.backgroundTask(.appRefresh(BackgroundRefresh.id)) { … }   // sync, refreshDay, plan, BackgroundRefresh.schedule()
```

`BackgroundRefresh.schedule()` — при уходе в фон, `cancel()` — при выходе. Зачем: записи Claude и сайта попадают в виджет без открытия приложения, напоминание не спрашивает о записанном, очередь уходит сама. iOS запускает это, когда сочтёт нужным: рассчитывать на время нельзя.

## Виджеты, элемент управления, Siri

Снимок пишет `NutriSession`, виджеты и Siri его только читают. От приложения нужно одно: при создании модели передать маршруты, которые просит Siri, «Команды» или кнопка «Сканировать».

```swift
IntentRoutes.shared.start { route in … go(route) }   // Shared/OpenNutri.swift; маршрут, пришедший раньше, подождёт
```

Нажатие на виджет приходит обычной ссылкой `nutri://` в `onOpenURL`. Что показать и сказать в данный момент, решает `Shared/DiaryFace.swift`.

## Проверка

Без Mac: `scripts/typecheck/platform.sh` (команда — в начале файла). Сверяет типы этой папки, `Nutri/Intents`, `Shared` и `NutriWidgets` с заглушками фреймворков и настоящим NutriKit, затем запускает тесты. Всё приложение целиком проверяет `scripts/typecheck/check.sh`.

Решения без платформы (`ReminderPlan`, `RetailCode`, слияние строк, проверка ответа модели) покрыты `NutriTests`. То, что видно только на iPhone, — проверяется руками на телефоне.
