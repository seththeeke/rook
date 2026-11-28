import Foundation
import Testing
import RookFormatting
import RookModels
import RookNetworking
@testable import RookFeatures
import RookWidgetData

/// Saturday 2026-03-14 12:00 in New York.
let dashNow = ISO8601.parse("2026-03-14T16:00:00Z")!
let nyCalendar: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/New_York")!
    return cal
}()

func daysAgo(_ days: Double) -> Date { dashNow.addingTimeInterval(-days * 86_400) }

@Suite("Completed workout pager")
struct PagerTests {
    @Test func skipsNonCompletedAndPagesUntilEnough() async throws {
        let api = FakeAPI()
        api.workoutPages = [
            nil: WorkoutListPage(items: [
                WorkoutInstance(workoutInstanceId: "live", status: .inProgress, startedAt: daysAgo(0), exercises: []),
                WorkoutInstance(workoutInstanceId: "x", status: .cancelled, startedAt: daysAgo(1), exercises: []),
            ], nextToken: "p2"),
            "p2": WorkoutListPage(items: [.completed("a", completedAt: daysAgo(2)), .completed("b", completedAt: daysAgo(3))], nextToken: "p3"),
            "p3": WorkoutListPage(items: [.completed("b", completedAt: daysAgo(3)), .completed("c", completedAt: daysAgo(40))], nextToken: nil),
        ]
        var pager = CompletedWorkoutPager()
        try await pager.load(api: api, minimumCount: 2)
        #expect(pager.workouts.map(\.id) == ["a", "b"])
        #expect(!pager.isExhausted)
        try await pager.load(api: api, minimumCount: 10)
        #expect(pager.workouts.map(\.id) == ["a", "b", "c"]) // deduped "b"
        #expect(pager.isExhausted)
        #expect(try await pager.loadNextPage(api: api) == 0)
        #expect(api.calls.get() == ["workouts", "workouts:p2", "workouts:p3"])
    }

    @Test func coversCutoffAndRespectsPageCap() async throws {
        let api = FakeAPI()
        api.workoutPages = [
            nil: WorkoutListPage(items: [.completed("a", completedAt: daysAgo(5))], nextToken: "p2"),
            "p2": WorkoutListPage(items: [.completed("b", completedAt: daysAgo(20))], nextToken: "p3"),
            "p3": WorkoutListPage(items: [.completed("c", completedAt: daysAgo(31))], nextToken: "p4"),
        ]
        var pager = CompletedWorkoutPager()
        try await pager.load(api: api, coveringBack: daysAgo(30))
        #expect(pager.workouts.count == 3)
        var capped = CompletedWorkoutPager()
        try await capped.load(api: api, coveringBack: daysAgo(30), maxPages: 1)
        #expect(capped.workouts.count == 1)
    }
}

@Suite("Workout presentation")
struct PresentationTests {
    @Test func titles() {
        let ex = { (name: String) in WorkoutExercise(exerciseId: name, exerciseName: name, modality: .setsReps) }
        let w = { (names: [String]) in WorkoutInstance(workoutInstanceId: "w", status: .completed, startedAt: dashNow, gymName: "Garage", exercises: names.map(ex)) }
        #expect(WorkoutPresentation.title(for: w(["Bench Press", "Back Squat"])) == "Bench, Back")
        #expect(WorkoutPresentation.title(for: w(["A", "B", "C", "D", "E"])) == "A, B, C +2")
        #expect(WorkoutPresentation.title(for: w([])) == "Garage")
    }

    @Test func exerciseDetails() {
        var e = WorkoutExercise(exerciseId: "b", exerciseName: "Bench", modality: .setsReps, sets: 3, reps: 8, weight: 135, weightUnit: .lbs)
        #expect(WorkoutPresentation.detail(for: e, fallbackUnit: .kg) == "3 × 8 @ 135 lbs")
        e.weight = 0
        #expect(WorkoutPresentation.detail(for: e, fallbackUnit: .kg) == "3 × 8 · Bodyweight")
        e.weight = nil
        #expect(WorkoutPresentation.detail(for: e, fallbackUnit: .kg) == "3 × 8")
        e.skipped = true
        #expect(WorkoutPresentation.detail(for: e, fallbackUnit: .kg) == "Skipped")
        let plank = WorkoutExercise(exerciseId: "p", exerciseName: "Plank", modality: .duration, durationSeconds: 45)
        #expect(WorkoutPresentation.detail(for: plank, fallbackUnit: .lbs) == "45 s")
        let noUnit = WorkoutExercise(exerciseId: "r", exerciseName: "Row", modality: .setsReps, weight: 60)
        #expect(WorkoutPresentation.detail(for: noUnit, fallbackUnit: .kg) == "3 × 8 @ 60 kg")
    }

    @Test func minutesAndVolume() {
        var w = WorkoutInstance.completed("w", completedAt: dashNow, minutes: 50, volume: 2000)
        #expect(WorkoutPresentation.minutes(for: w) == 50)
        #expect(WorkoutPresentation.volume(for: w) == 2000)
        w.durationMinutes = nil
        w.totalVolume = nil
        #expect(WorkoutPresentation.minutes(for: w) == 50)
        #expect(WorkoutPresentation.volume(for: w) == 0) // never computed on the phone
    }
}

@MainActor
@Suite("Dashboard")
struct DashboardModelTests {
    let api = FakeAPI()
    let expired = Locked(0)

    func makeModel() -> DashboardModel {
        DashboardModel(api: api, unit: .lbs, clock: Clock { dashNow }, calendar: nyCalendar) { [expired] in
            expired.mutate { $0 += 1 }
        }
    }

    @Test func emptyAccount() async {
        let model = makeModel()
        await model.load()
        #expect(model.state == .loaded)
        #expect(!model.hasAnyWorkouts)
        #expect(model.stats == .init(workoutsLast30Days: 0, saunaSessionsLast30Days: 0))
        #expect(model.personalRecords.isEmpty)
        #expect(model.recentWorkouts.isEmpty)
        #expect(model.currentWeek.count == 7)
    }

    @Test func thirtyDayCountOnlyIncludesTheLast30Days() async {
        api.global = GlobalMetrics(totalWorkouts: 40, currentStreak: 2, longestStreak: 9, workoutsLast30: 99)
        api.workoutPages = [nil: WorkoutListPage(items: [
            .completed("a", completedAt: daysAgo(1), minutes: 30, volume: 1000),
            .completed("b", completedAt: daysAgo(29), minutes: 40, volume: 2000),
            .completed("c", completedAt: daysAgo(31), minutes: 50, volume: 4000),
        ], nextToken: nil)]
        let model = makeModel()
        await model.load()
        #expect(model.stats == .init(workoutsLast30Days: 2, saunaSessionsLast30Days: 0))
        #expect(model.recentWorkouts.map(\.id) == ["a", "b", "c"])
    }

    @Test func personalRecordsCompareAcrossUnits() async {
        api.exerciseMetrics = [
            ExerciseMetricsSummary(exerciseId: "squat", exerciseName: "Squat", totalSessions: 5, maxWeight: 200, maxWeightUnit: .lbs),
            ExerciseMetricsSummary(exerciseId: "dead", exerciseName: "Deadlift", totalSessions: 3, maxWeight: 100, maxWeightUnit: .kg), // 220 lbs
            ExerciseMetricsSummary(exerciseId: "plank", exerciseName: "Plank", totalSessions: 9, maxWeight: 0),
            ExerciseMetricsSummary(exerciseId: "curl", exerciseName: "Curl", totalSessions: 2, maxWeight: 40),
        ]
        let model = makeModel()
        await model.load()
        model.recordRange = .allTime
        #expect(model.personalRecords.map(\.id) == ["dead", "squat", "curl"])
        #expect(model.personalRecords[0].unit == .kg)
        #expect(model.personalRecords[2].unit == .lbs) // falls back to the profile unit
    }

    @Test func personalRecordsDefaultToThePast30Days() async {
        func lift(_ id: String, _ weight: Double, _ unit: WeightUnit = .lbs, skipped: Bool = false) -> WorkoutExercise {
            WorkoutExercise(exerciseId: id, exerciseName: id.capitalized, modality: .setsReps, sets: 3, reps: 5, weight: weight, weightUnit: unit, skipped: skipped)
        }
        api.exerciseMetrics = [
            ExerciseMetricsSummary(exerciseId: "squat", exerciseName: "Squat", totalSessions: 9, maxWeight: 315, maxWeightUnit: .lbs),
            ExerciseMetricsSummary(exerciseId: "dead", exerciseName: "Deadlift", totalSessions: 4, maxWeight: 405, maxWeightUnit: .lbs),
            ExerciseMetricsSummary(exerciseId: "press", exerciseName: "Press", totalSessions: 2, maxWeight: 100, maxWeightUnit: .lbs),
        ]
        api.workoutPages = [nil: WorkoutListPage(items: [
            .completed("a", completedAt: daysAgo(2), exercises: [lift("squat", 225), lift("squat", 245), lift("press", 300, skipped: true)]),
            .completed("b", completedAt: daysAgo(20), exercises: [lift("squat", 235), lift("dead", 140, .kg)]), // 140 kg ≈ 309 lbs
            .completed("c", completedAt: daysAgo(60), exercises: [lift("squat", 275), lift("press", 95)]),
            .completed("d", completedAt: daysAgo(120), exercises: [lift("dead", 405)]),
        ], nextToken: nil)]
        let model = makeModel()
        await model.load()

        #expect(model.recordRange == .days30)
        let last30 = model.personalRecords
        #expect(last30.map(\.id) == ["dead", "squat"]) // skipped press is ignored
        #expect(last30[0].weight == 140 && last30[0].unit == .kg)
        #expect(last30[1].weight == 245 && last30[1].sessions == 2)

        model.recordRange = .days90
        #expect(model.personalRecords.map(\.id) == ["dead", "squat", "press"])
        #expect(model.personalRecords[1].weight == 275 && model.personalRecords[1].sessions == 3)

        model.recordRange = .allTime
        #expect(model.personalRecords.map { $0.weight } == [405, 315, 100])
        #expect(model.personalRecords[0].sessions == 4)
    }

    @Test func windowedRecordsUseSummarySessionsAndStayVisibleWhenEmpty() async {
        api.exerciseMetrics = [
            ExerciseMetricsSummary(
                exerciseId: "row", exerciseName: "Row", totalSessions: 3, maxWeight: 150, maxWeightUnit: .lbs,
                recentSessions: [RecentSession(completedAt: daysAgo(80), weight: 140), RecentSession(completedAt: daysAgo(45), weight: 150)]
            ),
        ]
        let model = makeModel()
        await model.load()
        #expect(model.hasAnyPersonalRecords)
        #expect(model.personalRecords.isEmpty) // nothing in the past 30 days
        model.recordRange = .days90
        #expect(model.personalRecords.map(\.weight) == [150])
        #expect(model.personalRecords.first?.sessions == 2)
        #expect(model.personalRecords.first?.trend == [140, 150])
    }

    @Test func weekStripRunsMondayToSundayAndMarksToday() async {
        // Server day keys alone don't mark days: they're UTC and shift late-evening sessions forward.
        api.global = GlobalMetrics(totalWorkouts: 2, completedDates: ["2026-03-09", "2026-03-14", "bad"])
        let model = makeModel()
        await model.load()
        let week = model.currentWeek
        #expect(week.map(\.key.description) == ["2026-03-09", "2026-03-10", "2026-03-11", "2026-03-12", "2026-03-13", "2026-03-14", "2026-03-15"])
        #expect(week.allSatisfy { !$0.hasWorkout })
        #expect(week.first { $0.isToday }?.key.description == "2026-03-14")
    }

    @Test func weekStripUsesTheLocalDayForLateEveningSessions() async {
        // New York is UTC-4 this week (DST began 2026-03-08).
        api.global = GlobalMetrics(totalWorkouts: 3, completedDates: ["2026-03-09", "2026-03-11", "2026-03-16"])
        api.workoutPages = [nil: WorkoutListPage(items: [
            // Sunday 15th, 10pm local = Monday 16th 02:00 UTC: still this week's Sunday.
            .completed("sun-night", completedAt: ISO8601.parse("2026-03-16T02:00:00Z")!),
            // Tuesday 10th, 9pm local = Wednesday 11th 01:00 UTC: Tuesday, not Wednesday.
            .completed("tue-night-sauna", completedAt: ISO8601.parse("2026-03-11T01:00:00Z")!, exercises: [Sauna.exercise(minutes: 20)]),
            // Sunday 8th, 10pm local = Monday 9th 02:00 UTC: last week, so not shown.
            .completed("last-sun-night", completedAt: ISO8601.parse("2026-03-09T02:00:00Z")!),
        ], nextToken: nil)]
        let model = makeModel()
        await model.load()
        #expect(model.currentWeek.map(\.activity) == [.none, .sauna, .none, .none, .none, .none, .workout])
        #expect(model.widgetSnapshot(steps: nil)?.days == ["2026-03-10": .sauna, "2026-03-15": .workout])
    }

    @Test func saunaSessionsAreCountedSeparately() async {
        api.workoutPages = [nil: WorkoutListPage(items: [
            .completed("lift", completedAt: daysAgo(1)),
            .completed("sauna-1", completedAt: daysAgo(2), exercises: [Sauna.exercise(minutes: 20)]),
            .completed("sauna-2", completedAt: daysAgo(20), exercises: [Sauna.exercise(minutes: 15)]),
            .completed("sauna-old", completedAt: daysAgo(40), exercises: [Sauna.exercise(minutes: 15)]),
        ], nextToken: nil)]
        let model = makeModel()
        await model.load()
        #expect(model.stats == .init(workoutsLast30Days: 1, saunaSessionsLast30Days: 2))
    }

    @Test func weekStripShowsWhatKindOfSession() async {
        // dashNow is Saturday 2026-03-14 (UTC); the week runs Mon 9 – Sun 15.
        let at = { (day: Int, hour: Int) in ISO8601.parse(String(format: "2026-03-%02dT%02d:00:00Z", day, hour))! }
        api.workoutPages = [nil: WorkoutListPage(items: [
            .completed("sat-lift", completedAt: at(14, 15)),
            .completed("sat-sauna", completedAt: at(14, 14), exercises: [Sauna.exercise(minutes: 20)]),
            .completed("thu-sauna", completedAt: at(12, 18), exercises: [Sauna.exercise(minutes: 20)]),
            .completed("tue-lift", completedAt: at(10, 18)),
            .completed("mon-lift-1", completedAt: at(9, 18)),
            .completed("mon-lift-2", completedAt: at(9, 12)),
        ], nextToken: nil)]
        let model = makeModel()
        await model.load()
        #expect(model.currentWeek.map(\.activity) == [.multiple, .workout, .none, .sauna, .none, .multiple, .none])
    }

    @Test func failureThenRetry() async {
        api.fail(.global, with: APIError.network(.notConnectedToInternet))
        let model = makeModel()
        await model.load()
        #expect(model.state == .failed(APIError.network(.notConnectedToInternet).userMessage))
        api.succeed(.global)
        await model.load()
        #expect(model.state == .loaded)
    }

    @Test func refreshFailureKeepsData() async {
        api.global = GlobalMetrics(totalWorkouts: 3)
        let model = makeModel()
        await model.load()
        api.fail(.exerciseMetrics, with: APIError.server(status: 500))
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.refreshError != nil)
        #expect(model.global.totalWorkouts == 3)
        #expect(!model.isRefreshing)
    }

    @Test func cancelledRefreshIsNotAnError() async {
        api.global = GlobalMetrics(totalWorkouts: 3)
        let model = makeModel()
        await model.load()
        api.fail(.global, with: CancellationError())
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.refreshError == nil)
        #expect(model.global.totalWorkouts == 3)
    }

    @Test func cancellingTheCallerDoesNotAbortTheLoad() async {
        api.global = GlobalMetrics(totalWorkouts: 3)
        let model = makeModel()
        await model.load()
        api.global = GlobalMetrics(totalWorkouts: 4)
        // Like SwiftUI's .refreshable task being cancelled while the refresh is running.
        let refresh = Task { await model.load() }
        refresh.cancel()
        await refresh.value
        #expect(model.refreshError == nil)
        #expect(model.global.totalWorkouts == 4)
    }

    @Test func overlappingLoadsShareOneFetch() async {
        let model = makeModel()
        let first = Task { await model.load() }
        let second = Task { await model.load() }
        await first.value
        await second.value
        #expect(api.count(.global) == 1)
        #expect(model.state == .loaded)
    }

    @Test func expiredSession() async {
        api.fail(.workouts, with: APIError.unauthorized)
        await makeModel().load()
        #expect(expired.get() == 1)
    }
}

@MainActor
@Suite("History")
struct HistoryModelTests {
    @Test func loadsPagesAndStopsAtEnd() async {
        let api = FakeAPI()
        api.workoutPages = [
            nil: WorkoutListPage(items: (0..<25).map { .completed("a\($0)", completedAt: daysAgo(Double($0))) }, nextToken: "p2"),
            "p2": WorkoutListPage(items: (0..<10).map { .completed("b\($0)", completedAt: daysAgo(Double(30 + $0))) }, nextToken: nil),
        ]
        let model = HistoryModel(api: api) {}
        await model.loadFirstPage()
        #expect(model.workouts.count == 25)
        #expect(!model.reachedEnd)
        await model.loadFirstPage() // idempotent
        #expect(api.count(.workouts) == 1)
        await model.loadMoreIfNeeded(currentId: "a3") // not the last row
        #expect(api.count(.workouts) == 1)
        await model.loadMoreIfNeeded(currentId: model.workouts.last!.id)
        #expect(model.workouts.count == 35)
        #expect(model.reachedEnd)
    }

    @Test func errorsAndRetry() async {
        let api = FakeAPI()
        api.fail(.workouts, with: APIError.network(.timedOut))
        let model = HistoryModel(api: api) {}
        await model.loadFirstPage()
        #expect(model.errorMessage != nil)
        api.succeed(.workouts)
        await model.retry()
        #expect(model.errorMessage == nil)
        #expect(model.reachedEnd)
    }

    @Test func expiredSession() async {
        let api = FakeAPI()
        api.fail(.workouts, with: APIError.unauthorized)
        let expired = Locked(false)
        let model = HistoryModel(api: api) { expired.set(true) }
        await model.loadFirstPage()
        #expect(expired.get())
    }
}

@MainActor
@Suite("Widget sync")
struct WidgetSyncTests {
    @Test func dashboardSnapshotMirrorsTheDashboard() async throws {
        let api = FakeAPI()
        api.workoutPages = [nil: WorkoutListPage(items: [
            .completed("lift", completedAt: ISO8601.parse("2026-03-13T18:00:00Z")!),
            .completed("sauna", completedAt: ISO8601.parse("2026-03-12T18:00:00Z")!, exercises: [Sauna.exercise(minutes: 20)]),
        ], nextToken: nil)]
        let model = DashboardModel(api: api, unit: .lbs, clock: Clock { dashNow }, calendar: nyCalendar) {}
        #expect(model.widgetSnapshot(steps: 10) == nil) // not loaded yet
        await model.load()
        let snapshot = try #require(model.widgetSnapshot(steps: 4_200))
        #expect(snapshot.workoutsLast30Days == 1)
        #expect(snapshot.saunaSessionsLast30Days == 1)
        #expect(snapshot.days == ["2026-03-13": .workout, "2026-03-12": .sauna])
        #expect(snapshot.steps == 4_200)
        #expect(snapshot.stepsDay == "2026-03-14")
        #expect(model.widgetSnapshot(steps: nil)?.stepsDay == nil)
    }

    @Test func reloadsOnlyWhenFiguresChange() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sync-\(UUID().uuidString).json")
        let store = DashboardSnapshotStore(url: url)
        var reloads = 0
        let sync = WidgetSync(store: store) { reloads += 1 }
        var snapshot = DashboardSnapshot(updatedAt: dashNow, workoutsLast30Days: 3, saunaSessionsLast30Days: 1, days: [:], steps: 100, stepsDay: "2026-03-14")

        sync.update(nil)
        #expect(reloads == 0)
        sync.update(snapshot)
        #expect(reloads == 1)
        snapshot.steps = 250
        sync.update(snapshot)
        #expect(reloads == 1) // steps alone: saved, no reload
        #expect(store.load()?.steps == 250)
        snapshot.workoutsLast30Days = 4
        sync.update(snapshot)
        #expect(reloads == 2)
        sync.clear()
        #expect(reloads == 3)
        #expect(store.load() == nil)
    }
}
