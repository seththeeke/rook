import Foundation
import Observation
import RookFormatting
import RookModels
import RookNetworking
import RookWidgetData

/// The dashboard's data and derived figures.
///
/// Fixes relative to the web dashboard (spec §6.6–6.8): "last 30 days" figures are computed from
/// workouts actually completed in the last 30 days; units come from the profile/exercise. The week strip
/// places each loaded workout on the local day of its `completedAt`, not the server's UTC day keys
/// (`GlobalMetrics.completedDates`), which put late-evening sessions on the following day.
@MainActor
@Observable
public final class DashboardModel {
    public enum LoadState: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    public struct Stats: Equatable, Sendable {
        /// Completed workouts in the last 30 days, not counting sauna sessions.
        public var workoutsLast30Days: Int
        /// Completed sauna-only workouts in the last 30 days.
        public var saunaSessionsLast30Days: Int
    }

    /// What a day in the week strip shows (shared with the home-screen widgets).
    public typealias DayActivity = RookWidgetData.DayActivity

    public struct PersonalRecord: Equatable, Identifiable, Sendable {
        public var id: String
        public var exerciseName: String
        public var weight: Double
        public var unit: WeightUnit
    /// The Personal Records card's filter. Defaults to the past 30 days.
    public var recordRange: TrendRange = .days30
    /// The filters the Personal Records card offers.
    public static let recordRanges: [TrendRange] = [.days30, .days90, .allTime]
        /// Sessions in the selected range (all sessions for All Time).
        public var sessions: Int
        /// The last (up to 10) sessions' values, oldest first, in `unit` (the row's sparkline).
        public var trend: [Double] = []
    }

    public struct WeekDay: Equatable, Identifiable, Sendable {
        public var id: String { key.description }
        public var date: Date
        public var key: DayKey
        public var letter: String
        public var isToday: Bool
        public var activity: DayActivity
        public var hasWorkout: Bool { activity != .none }
    }

    public private(set) var state: LoadState = .loading
    public private(set) var isRefreshing = false
    /// Non-blocking error when a refresh fails but earlier data is still shown.
    public private(set) var refreshError: String?
    public private(set) var global: GlobalMetrics = .empty
    public private(set) var exerciseMetrics: [ExerciseMetricsSummary] = []
    public private(set) var completedWorkouts: [WorkoutInstance] = []
    /// The Muscle Focus card's data; nil until the first successful load.
    public private(set) var heatmap: DashboardHeatmap?
    /// Set when the heatmap failed to load. The card shows it (with retry) without failing the dashboard.
    public private(set) var heatmapError: String?

    public var unit: WeightUnit
    /// The Personal Records card's filter. Defaults to the past 30 days.
    public var recordRange: TrendRange = .days30
    /// The filters the Personal Records card offers.
    public static let recordRanges: [TrendRange] = [.days30, .days90, .allTime]

    private let api: RookAPI
    private let clock: Clock
    let calendar: Calendar
    /// Exercise session histories; cleared on every load so trend screens refetch after a workout.
    public let sessionCache: ExerciseSessionCache
    private let onSessionExpired: @MainActor () async -> Void

    public init(
        api: RookAPI,
        unit: WeightUnit,
        clock: Clock = .system,
        calendar: Calendar = .current,
        sessionCache: ExerciseSessionCache = ExerciseSessionCache(),
        onSessionExpired: @escaping @MainActor () async -> Void
    ) {
        self.api = api
        self.unit = unit
        self.clock = clock
        self.calendar = calendar
        self.sessionCache = sessionCache
        self.onSessionExpired = onSessionExpired
    }

    // MARK: - Loading

    /// The load currently running, shared by overlapping callers (pull-to-refresh, foregrounding, first appear).
    private var inFlight: Task<Void, Never>?

    /// Loads (or refreshes) the dashboard.
    ///
    /// The fetch runs in its own task, so cancelling the caller doesn't abort it: SwiftUI's `.refreshable`
    /// cancels its task when the view updates mid-refresh, which used to surface as an error on every pull.
    /// Overlapping calls join the load already in flight instead of starting another.
    public func load() async {
        if let inFlight {
            await inFlight.value
            return
        }
        let task = Task { await performLoad() }
        inFlight = task
        await task.value
        inFlight = nil
    }

    private func performLoad() async {
        if state != .loaded { state = .loading } else { isRefreshing = true }
        refreshError = nil
        defer { isRefreshing = false }
        // The heatmap loads alongside but never fails the dashboard; it reports its own error.
        let heatmapLoad = Task { await self.loadHeatmap() }
        do {
            // 90 days back covers both the 30-day stats and the 90-day Personal Records filter.
            let cutoff = clock.now().addingTimeInterval(-90 * 86_400)
            async let metrics = api.fetchGlobalMetrics()
            async let perExercise = api.fetchExerciseMetrics()
            async let history = Self.loadRecentHistory(api: api, cutoff: cutoff)
            let (g, e, h) = try await (metrics, perExercise, history)
            global = g
            exerciseMetrics = e
            sessionCache.removeAll()
            completedWorkouts = h
            state = .loaded
            await heatmapLoad.value
        } catch is CancellationError {
            // Not a failure: keep whatever is shown, without an error message.
            if state != .loaded { state = .failed(userMessage(for: APIError.network(.cancelled))) }
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return }
            if state == .loaded {
                refreshError = userMessage(for: error)
            } else {
                state = .failed(userMessage(for: error))
            }
        }
    }

    /// Loads (or retries) the Muscle Focus heatmap on its own; earlier data stays shown on failure.
    public func loadHeatmap() async {
        do {
            heatmap = try await api.fetchDashboardHeatmap()
            heatmapError = nil
        } catch is CancellationError {
            return
        } catch {
            // An expired session is handled by the dashboard load itself.
            if isSessionExpired(error) { return }
            heatmapError = userMessage(for: error)
        }
    }

    private nonisolated static func loadRecentHistory(api: RookAPI, cutoff: Date) async throws -> [WorkoutInstance] {
        var pager = CompletedWorkoutPager()
        try await pager.load(api: api, minimumCount: 5, coveringBack: cutoff, maxPages: 6)
        return pager.workouts
    }

    // MARK: - Derived

    var thirtyDaysAgo: Date { clock.now().addingTimeInterval(-30 * 86_400) }

    public var hasAnyWorkouts: Bool { global.totalWorkouts > 0 || !completedWorkouts.isEmpty }

    public var stats: Stats {
        let cutoff = thirtyDaysAgo
        let recent = completedWorkouts.filter { ($0.completedAt ?? .distantPast) >= cutoff }
        let saunas = recent.filter(Sauna.isSaunaWorkout).count
        return Stats(workoutsLast30Days: recent.count - saunas, saunaSessionsLast30Days: saunas)
    }

    /// Top five lifts by max weight in `recordRange`. Mixed units are compared fairly by converting to pounds.
    public var personalRecords: [PersonalRecord] {
        personalRecords(in: recordRange)
    }

    /// True when the account has any weighted lift, so the card stays visible (with its filter) even
    /// when the selected range has no records.
    public var hasAnyPersonalRecords: Bool { exerciseMetrics.contains { $0.maxWeight > 0 } }

    public func personalRecords(in range: TrendRange) -> [PersonalRecord] {
        guard let start = range.start(now: clock.now(), calendar: calendar) else { return allTimeRecords }
        return windowedRecords(since: start)
    }

    private var allTimeRecords: [PersonalRecord] {
        exerciseMetrics
            .filter { $0.maxWeight > 0 }
            .sorted { Self.pounds($0.maxWeight, $0.maxWeightUnit) > Self.pounds($1.maxWeight, $1.maxWeightUnit) }
            .prefix(5)
            .map {
                let recordUnit = $0.maxWeightUnit ?? unit
                return PersonalRecord(
                    id: $0.exerciseId, exerciseName: $0.exerciseName, weight: $0.maxWeight,
                    unit: recordUnit, sessions: $0.totalSessions,
                    trend: Self.sparkline($0, unit: recordUnit)
                )
            }
    }

    /// Heaviest session per lift since `start`, from the loaded workouts (one session per exercise per
    /// workout, heaviest entry wins, skipped ones ignored: the same rule the backend's session history uses)
    /// plus each summary's recent sessions, in case paging stopped before `start`.
    private func windowedRecords(since start: Date) -> [PersonalRecord] {
        struct Best { var name: String; var weight: Double; var unit: WeightUnit; var sessions: Set<Date> }
        var best: [String: Best] = [:]
        func add(_ id: String, _ name: String, _ weight: Double, _ unit: WeightUnit, _ at: Date) {
            guard weight > 0, at >= start else { return }
            var entry = best[id] ?? Best(name: name, weight: weight, unit: unit, sessions: [])
            if Self.pounds(weight, unit) > Self.pounds(entry.weight, entry.unit) {
                entry.weight = weight
                entry.unit = unit
            }
            entry.sessions.insert(at)
            best[id] = entry
        }
        for workout in completedWorkouts {
            guard let completedAt = workout.completedAt else { continue }
            var heaviest: [String: WorkoutExercise] = [:]
            for exercise in workout.exercises where !exercise.skipped {
                if let existing = heaviest[exercise.exerciseId], (existing.weight ?? 0) >= (exercise.weight ?? 0) { continue }
                heaviest[exercise.exerciseId] = exercise
            }
            for exercise in heaviest.values {
                add(exercise.exerciseId, exercise.exerciseName, exercise.weight ?? 0, exercise.weightUnit ?? unit, completedAt)
            }
        }
        let summaries = Dictionary(exerciseMetrics.map { ($0.exerciseId, $0) }, uniquingKeysWith: { first, _ in first })
        for summary in exerciseMetrics {
            for session in summary.recentSessions {
                add(summary.exerciseId, summary.exerciseName, session.weight, session.weightUnit ?? summary.maxWeightUnit ?? unit, session.completedAt)
            }
        }
        return best
            .sorted { lhs, rhs in
                let (l, r) = (Self.pounds(lhs.value.weight, lhs.value.unit), Self.pounds(rhs.value.weight, rhs.value.unit))
                return l != r ? l > r : lhs.value.name < rhs.value.name
            }
            .prefix(5)
            .map { id, entry in
                PersonalRecord(
                    id: id, exerciseName: summaries[id]?.exerciseName ?? entry.name, weight: entry.weight,
                    unit: entry.unit, sessions: entry.sessions.count,
                    trend: summaries[id].map { Self.sparkline($0, unit: entry.unit) } ?? []
                )
            }
    }

    public var currentWeek: [WeekDay] {
        var sessions: [DayKey: [Bool]] = [:] // local day → isSauna for each loaded workout
        for workout in completedWorkouts {
            guard let completedAt = workout.completedAt else { continue }
            sessions[DayKey(localDay: completedAt, calendar: calendar), default: []].append(Sauna.isSaunaWorkout(workout))
        }
        let today = DayKey(localDay: clock.now(), calendar: calendar)
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        return CalendarMath.mondayWeek(containing: clock.now(), calendar: calendar).enumerated().map { index, date in
            let key = DayKey(localDay: date, calendar: calendar)
            return WeekDay(
                date: date, key: key, letter: letters[index], isToday: key == today,
                activity: Self.activity(sessions[key] ?? [])
            )
        }
    }

    public var recentWorkouts: [WorkoutInstance] { Array(completedWorkouts.prefix(5)) }

    /// The figures the home-screen widgets show; nil until the dashboard has loaded.
    public func widgetSnapshot(steps: Int?) -> DashboardSnapshot? {
        guard state == .loaded else { return nil }
        let stats = stats
        let now = clock.now()
        var days: [String: DayActivity] = [:]
        for day in currentWeek where day.activity != .none {
            days[day.key.description] = day.activity
        }
        return DashboardSnapshot(
            updatedAt: now,
            workoutsLast30Days: stats.workoutsLast30Days,
            saunaSessionsLast30Days: stats.saunaSessionsLast30Days,
            days: days,
            steps: steps,
            stepsDay: steps == nil ? nil : DayKey(localDay: now, calendar: calendar).description
        )
    }

    static func activity(_ sessions: [Bool]) -> DayActivity {
        switch sessions.count {
        case 0: .none
        case 1: sessions[0] ? .sauna : .workout
        default: .multiple
        }
    }

    static func pounds(_ weight: Double, _ unit: WeightUnit?) -> Double {
        unit == .kg ? weight * 2.20462 : weight
    }
}
