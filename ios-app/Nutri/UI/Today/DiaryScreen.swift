import NutriKit
import SwiftUI

/// "Today": the dial, the macros, the journal, each on its card. Looks like the site 0.8.0 (Today.tsx).
struct DiaryScreen: View {
    @Environment(AppModel.self) private var app
    /// The day before the one on the screen, for "Like yesterday".
    @State private var previous: DayState?
    @State private var movingToMeal: DiaryEntry?
    @State private var movingToDay: DiaryEntry?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var refused: Journal.Row?
    /// The large title has gone up into the bar: there the whole weekday does not fit in Lithuanian ("gruodžio 10 d., ketvirtadi…").
    @State private var isScrolled = false

    var body: some View {
        NavigationStack {
            content
                .background(Theme.bg)
                .navigationTitle(Text(verbatim: DayText.title(app.date, today: app.today, isShort: typeSize > .xLarge)))
                .dateSubtitle(typeSize.isAccessibilitySize ? nil : isScrolled ? DayText.compact(app.date, today: app.today)
                                                                    : DayText.long(app.date, today: app.today))
                .toolbar { buttons }
        }
        .task(id: app.date) { await loadPrevious() }
        // The arrows keep the focus of VoiceOver where it is, and the title of the bar is not read again.
        .onChange(of: app.date) { _, date in AccessibilityNotification.Announcement(DayText.spoken(date, today: app.today)).post() }
        .sheet(item: $movingToDay) { entry in
            DayPicker(title: "To another day", date: entry.date) { date in Task { await app.update(entry, EntryChange(date: date)) } }
        }
        .modifier(MoveDialog(entry: $movingToMeal) { move($0, to: $1) })
        .modifier(RefusedDialog(row: $refused))
    }

    @ViewBuilder
    private var content: some View {
        if let state = app.day, state.loadedAt != nil || !state.day.entries.isEmpty || !state.rejected.isEmpty {
            DayList(state: state, previous: previous, actions: actions, turns: turns, isScrolled: $isScrolled)
        } else if let failure = app.dayFailure {
            LoadFailure("This day is not loaded", reason: failure) { Task { await app.refresh() } }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The arrows next to the calendar, as on the site. Another day shows the way back to today at the other end of the bar: the large title
    /// of the system cannot be pressed.
    @ToolbarContentBuilder
    private var buttons: some ToolbarContent {
        // With an id: `if` takes only items that have one.
        if !app.isToday {
            ToolbarItem(id: "today", placement: .topBarLeading) {
                Button("Today") { Task { await app.showToday() } }
                    .accessibilityIdentifier("today")
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Previous day", systemImage: "chevron.backward", action: turns.back)
                .accessibilityIdentifier("day-before")
            Button("Next day", systemImage: "chevron.forward") { turns.forward?() }
                .disabled(turns.forward == nil)
                .accessibilityIdentifier("day-after")
            Button("Choose a day", systemImage: "calendar") { app.router.sheet = .calendar }
            Button("Profile", systemImage: "person.crop.circle") { app.openProfile() }
        }
    }
    /// The arrows and the side swipe on the card of the day.
    private var turns: DayTurns {
        DayTurns(back: { Task { await app.turnDay(by: -1) } }, forward: app.nextDate == nil ? nil : { Task { await app.turnDay(by: 1) } })
    }

    private var actions: JournalActions {
        JournalActions(open: { app.router.sheet = .entry($0) },
                       delete: { entry in Task { await app.delete(entry) } },
                       move: { move($0, to: $1) },
                       chooseMeal: { movingToMeal = $0 },
                       chooseDay: { movingToDay = $0 },
                       resolve: { refused = $0 },
                       add: { app.openAdd(meal: $0) },
                       repeatMeal: { offer in Task { await app.repeatMeal(offer.meal, from: offer.source) } })
    }
    private func move(_ entry: DiaryEntry, to meal: Meal) { Task { await app.update(entry, EntryChange(meal: meal)) } }

    private func loadPrevious() async {
        guard let store = app.store else { return }
        let date = app.date.adding(days: -1)
        previous = await store.day(date)
        if previous?.loadedAt == nil, let fresh = try? await store.refreshDay(date), date == app.date.adding(days: -1) { previous = fresh }
    }
}

/// The scrolling part: the head of the day, the state of the queue, the meals or "Start the day".
private struct DayList: View {
    let state: DayState
    let previous: DayState?
    let actions: JournalActions
    let turns: DayTurns
    @Binding var isScrolled: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var headHeight: CGFloat = 380
    @State private var isHeadAway = false

    var body: some View {
        let journal = Journal(state, timeZone: app.clock.timeZone)
        ScrollViewReader { scroll in
            List {
                longDate
                head
                begin
                plans
                notes(scroll)
                marksHint
                queue
                VitaminsRow(day: state.day)
                meals(journal)
                if app.settings.health.readsActivity || state.day.activity != nil { ActivityRows(date: state.day.date, counted: state.day.activity) }
                Color.clear.frame(height: Space.s8).journalRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            // The fields of "Your daily target" have a number pad without a return key.
            .scrollDismissesKeyboard(.interactively)
            .animation(Motion.of(Motion.row, reduce: reduceMotion), value: journal.rowIDs)
            .refreshable { await app.refresh() }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > headHeight } action: { _, isAway in
                withAnimation(Motion.quick) { isHeadAway = isAway }
            }
            .overlay(alignment: .top) { if isHeadAway { PinnedDay(state: state).transition(.opacity) } }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 40 } action: { _, isUp in isScrolled = isUp }
            .onChange(of: app.router.mealToShow, initial: true) { _, meal in show(meal, scroll) }
            #if DEBUG
            // The pictures for the store: all four plans; the lunch Claude logged; the refused dinner; the open dish.
            .task { await DemoLaunch.scroll(scroll, to: "plans", anchor: .center, on: .diaryPlans) }
            .task { await DemoLaunch.scroll(scroll, to: Meal.lunch, anchor: .center, on: .diaryLunch) }
            .task { await DemoLaunch.scroll(scroll, to: Meal.dinner, anchor: .center, on: .diaryRefused) }
            .task { await DemoLaunch.scroll(scroll, to: Meal.lunch, anchor: .top, on: .diaryDish) }
            #endif
        }
        .task(id: app.aiNewSince) { await showNewEntries() }
        .task(id: journal.isEmpty) { if journal.isEmpty { await app.checkAIConnections() } }
    }

    private var head: some View {
        DayHead(state: state, turns: turns) { app.router.sheet = .dayDetails }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            .journalRow(top: Space.s2, bottom: Space.s4)
    }
    /// A new person: five questions, the number, then the plans just below. As on the site (Begin.tsx).
    @ViewBuilder
    private var begin: some View {
        if app.offersBegin {
            BeginCard()
                .journalRow(bottom: Space.s4)
                .id("begin")
        }
    }
    /// Only today: a target does not change the days before.
    @ViewBuilder
    private var plans: some View {
        if app.isToday, let goals = state.day.goals, goals.lacksMacros, let kcal = goals.kcal {
            PlanOffer(kcal: kcal, pick: { await app.take($0) }, setOwn: { app.openProfile(.targets) })
                .journalRow(bottom: Space.s4)
                .id("plans")
        }
    }
    @ViewBuilder
    private func notes(_ scroll: ScrollViewProxy) -> some View {
        let notes = DayNote.all(state, failure: app.dayFailure, timeZone: app.clock.timeZone, offersBegin: app.offersBegin)
        if !notes.isEmpty {
            DayNotes(notes: notes, openAI: { show($0, scroll) }, setTarget: { app.openProfile(.targets) })
                .journalRow(bottom: Space.s3)
        }
    }

    /// What "≥" and "≈" mean: once on this iPhone, on the first day they are on the page.
    @ViewBuilder
    private var marksHint: some View {
        if app.offersMarksHint { MarksHint().journalRow(bottom: Space.s4) }
    }

    /// Newer systems have it under the title, in a single line: too short for accessibility sizes.
    @ViewBuilder
    private var longDate: some View {
        if #available(iOS 26, *), !typeSize.isAccessibilitySize { EmptyView() } else {
            Text(verbatim: DayText.long(state.day.date, today: app.today))
                .font(Typo.rowSub.weight(.semibold))
                .foregroundStyle(Theme.ink2)
                .journalRow()
        }
    }

    /// Newer systems say it over the tab bar.
    @ViewBuilder
    private var queue: some View {
        if app.isWaitingForNetwork || app.isSending {
            if #available(iOS 26.1, *) { EmptyView() } else {
                QueueStatus()
                    .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Radius.r2, style: .continuous))
                    .journalRow(bottom: Space.s4)
            }
        }
        // Of other days, weights and products too: they have no row here.
        if app.rejected.contains(where: { refusal in !state.rejected.contains { $0.id == refusal.id } || refusal.entry == nil }) {
            NoteBox(String(localized: "Changes that were not saved: \(app.rejected.count)"), isWarning: true, actionTitle: "Show") {
                app.router.sheet = .rejected
            }
            .journalRow(bottom: Space.s4)
        }
        if app.offeredTimeZone != nil { TimeZoneNote().journalRow(bottom: Space.s4) }
    }

    @ViewBuilder
    private func meals(_ journal: Journal) -> some View {
        if journal.isEmpty {
            StartDayRows(offer: RepeatOffer(startMeal, from: previous), isToday: app.isToday, repeatMeal: actions.repeatMeal)
        } else {
            ForEach(journal.meals) { part in
                MealRows(part: part, offer: part.rows.isEmpty ? RepeatOffer(part.meal, from: previous) : nil, isToday: app.isToday,
                         isNew: app.isNew, actions: actions)
            }
        }
    }
    /// The meal of this hour; a past day is written from the morning on.
    private var startMeal: Meal { app.isToday ? app.currentMeal : .breakfast }

    private func show(_ meal: Meal?, _ scroll: ScrollViewProxy) {
        guard let meal else { return }
        app.router.mealToShow = nil
        Task {
            // A list that has just appeared does not scroll yet.
            try? await Task.sleep(for: .milliseconds(100))
            withAnimation(Motion.of(Motion.row, reduce: reduceMotion)) { scroll.scrollTo(meal, anchor: .center) }
        }
    }
    private func showNewEntries() async {
        guard app.aiNewSince != nil else { return }
        try? await Task.sleep(for: .seconds(1.5))
        if !Task.isCancelled { app.sawNewEntries() }
    }
}

/// "Move": to which of the other three meals.
private struct MoveDialog: ViewModifier {
    @Binding var entry: DiaryEntry?
    let move: (DiaryEntry, Meal) -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog("Move to", isPresented: isShown, titleVisibility: .visible, presenting: entry) { entry in
            ForEach(Meal.allCases.filter { $0 != entry.meal }, id: \.self) { meal in
                Button(meal.title) { move(entry, meal) }
            }
        } message: { Text(verbatim: $0.name) }
    }
    private var isShown: Binding<Bool> { Binding(get: { entry != nil }, set: { if !$0 { entry = nil } }) }
}

/// What to do with a change the server has refused.
private struct RefusedDialog: ViewModifier {
    @Binding var row: Journal.Row?
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.confirmationDialog("Not saved", isPresented: isShown, titleVisibility: .visible, presenting: row) { row in
            if let id = row.rejection {
                Button("Retry") { Task { await app.retryRejected(id) } }
                Button("Delete", role: .destructive) { Task { await app.discardRejected(id) } }
            }
        } message: { row in
            if case .refused(let reason) = row.status { Text(verbatim: row.entry.name + "\n" + reason) }
        }
    }
    private var isShown: Binding<Bool> { Binding(get: { row != nil }, set: { if !$0 { row = nil } }) }
}

private extension View {
    /// The full date under the title. Older systems have no place for it in the bar: there "Today" stands alone.
    @ViewBuilder
    func dateSubtitle(_ text: String?) -> some View {
        if #available(iOS 26, *), let text { navigationSubtitle(Text(verbatim: text)) } else { self }
    }
}

#Preview("Diary") { DiaryScreen().demo() }
#Preview("Diary: no network") { DiaryScreen().demo(.offline) }
