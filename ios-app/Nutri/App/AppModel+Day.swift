import NutriKit
import SwiftUI
import UIKit

// What the diary asks for besides logging, changing and deleting: paging the days, repeating a meal, photos, the marks of the AI.
extension AppModel {
    // MARK: Paging

    /// The last day the diary opens: tomorrow's food can be written down today. The calendar and the arrows stop here.
    var latestDate: DiaryDate { today.adding(days: 1) }
    /// The day the arrow "Next day" opens; nil on `latestDate`.
    var nextDate: DiaryDate? { date < latestDate ? date.adding(days: 1) : nil }

    /// The arrows and the side swipe of the diary: one day back (-1) or forward (1), never past `latestDate`. Counts from the day still being
    /// read after a quick tap, so every tap is a day.
    func turnDay(by days: Int) async {
        let target = (opening ?? date).adding(days: days)
        guard target <= latestDate else { return }
        await show(target)
    }
    /// "Today" at the top of another day.
    func showToday() async { await show(today) }

    /// "Like yesterday": copies a meal of another day to the day on the screen, with "Undo". It needs the network: sent twice, it would
    /// double the meal. The capsule says why when it fails.
    @discardableResult
    func repeatMeal(_ meal: Meal, from source: DiaryDate) async -> Bool {
        guard let store, !isCopying else { return false }
        isCopying = true
        defer { isCopying = false }
        let target = date
        return await attempt {
            let before = Set(await store.day(target).day.entries.map(\.id))
            let after = try await store.copyMeal(meal, from: source, to: target)
            let copies = after.day.entries.filter { !before.contains($0.id) }
            await readDay()
            play(.saved)
            notice = UndoNotice(String(localized: "Logged: \(meal.title)")) { [weak self] in
                Task { await self?.change(.deleted) { store in for entry in copies { try await store.delete(entry) } } }
            }
        }
    }

    /// Shares the calories of the day between protein, fat and carbs, from today on. The target for fibre stays as it was.
    func take(_ plan: MacroPlan) async {
        guard let store, let goals = day?.day.savedGoals, let kcal = goals.kcal else { return }
        await attempt {
            _ = try await store.setGoals(plan.goals(kcal: kcal, fiber: goals.fiber))
            await readDay()
            play(.saved)
            notice = UndoNotice(String(localized: "Saved"))
        }
    }

    // MARK: The first target

    /// "Your daily target" on the page of today (BeginCard.swift): while there is no target, until the person closes it. Only for a day the
    /// server has answered for: a copy it has never seen has no target either.
    var offersBegin: Bool {
        guard isToday, let day, day.loadedAt != nil, !settings.isBeginClosed else { return false }
        return (day.day.goals?.kcal ?? 0) <= 0
    }
    /// "Set a target" under the dial stays.
    func closeBegin() { settings.isBeginClosed = true }

    /// The number of the card. The calculation goes first, so what it refuses is not saved; then the data go to the profile and a new weight
    /// to today, as on the site. nil while a field is missing or wrong. Throws what the server or the network says: the card shows it in place.
    func calculateTarget(_ draft: BeginDraft) async throws -> GoalSuggestion? {
        guard let calculation = draft.calculation(thisYear: today.year) else { return nil }
        let suggestion = try await session.api.calculateGoals(calculation)
        if let user = me?.user, let change = draft.person.change(from: user) { _ = try await session.updateProfile(change) }
        if let kg = draft.weightToLog { await logWeight(kg) }
        return suggestion
    }
    /// Only the calories: how to share them is the next question, on the same page (`PlanOffer`). Needs the network.
    func takeTarget(kcal: Double) async throws {
        guard let store else { return }
        _ = try await store.setGoals(Goals(kcal: kcal))
        await readDay()
        play(.saved)
        notice = UndoNotice(String(localized: "Saved"))
    }

    // MARK: The signs

    /// The line under the head of the day that says what "≥" and "≈" mean (MarksHint): on the first day a sign is on the page, once on this
    /// iPhone, until it is closed. A tap on a sign says the same any time.
    var offersMarksHint: Bool {
        guard let day, day.counted.showsSigns, !settings.isMarksHintClosed else { return false }
        return settings.marksHintDay.map { $0 == today } ?? true
    }
    /// The line has been on the screen: after today it is not offered again.
    func sawMarksHint() { if settings.marksHintDay == nil { settings.marksHintDay = today } }
    func closeMarksHint() { settings.isMarksHintClosed = true }

    /// Sends the photo and puts it on the entry at once. `jpeg` comes from `CameraCaptureView` or `preparedPhoto()`.
    @discardableResult
    func setPhoto(_ jpeg: Data, of entry: DiaryEntry) async -> Bool {
        var photoID: String?
        let isSent = await attempt {
            let id = try await session.api.uploadPhoto(jpeg)
            if let image = UIImage(data: jpeg) { photos.remember(image, id: id) }
            photoID = id
        }
        guard isSent, let photoID else { return false }
        return await update(entry, EntryChange(photoID: .set(photoID)))
    }

    /// The AI has written it since the person last looked at the diary: its blue line appears slowly, once.
    func isNew(_ entry: DiaryEntry) -> Bool {
        guard entry.isByAI, let aiNewSince, let written = entry.createdAt else { return false }
        return written > aiNewSince
    }
    /// The marks have been shown.
    func sawNewEntries() {
        guard let since = aiNewSince, let latest = day?.day.entries.filter(isNew).compactMap(\.createdAt).max() else { return }
        aiNewSince = nil
        settings.aiSeenAt = max(since, latest)
    }

    /// The time zone of the iPhone, when its clock shows another time than the diary's. nil also after the person has hidden the offer for it.
    var offeredTimeZone: TimeZone? {
        let moment = clock.now()
        guard me != nil, phoneZone.secondsFromGMT(for: moment) != clock.timeZone.secondsFromGMT(for: moment),
              settings.hiddenTimeZone != phoneZone.identifier else { return nil }
        return phoneZone
    }
    /// Moves the diary to the time of the iPhone: from now on its days begin and end by it.
    func useTimeZoneOfPhone() async {
        let isSaved = await attempt { _ = try await session.updateProfile(ProfileChange(timeZoneID: phoneZone.identifier)) }
        if isSaved { play(.saved) }
    }

    /// Asked when an empty day is on the screen. Without an answer nothing is offered.
    func checkAIConnections() async {
        if let connections = try? await session.api.connections() { hasAIConnection = !connections.isEmpty }
    }
}
