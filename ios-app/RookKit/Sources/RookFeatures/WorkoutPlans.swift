import Foundation
import Observation
import RookFormatting
import RookModels
import RookNetworking

// Workout plans (specs/workout-plan.md): build, list, view, edit and delete plans. Plans only simulate
// training; nothing here creates workouts or touches metrics.

/// Plan dates are day keys in the user's calendar ("YYYY-MM-DD"), never shifted by time zone.
public enum PlanDates {
    public static func key(_ date: Date, calendar: Calendar = .current) -> String {
        DayKey(localDay: date, calendar: calendar).description
    }

    public static func date(_ key: String, calendar: Calendar = .current) -> Date? {
        guard let day = DayKey(key) else { return nil }
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }

    /// Whole days from `start` to `end` (by calendar day).
    public static func days(from start: Date, to end: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }

    /// "Dec 14, 2026 – Jan 11, 2027" (or the same with the year once when both share it).
    public static func rangeText(start: String, end: String, calendar: Calendar = .current) -> String {
        guard let s = date(start, calendar: calendar), let e = date(end, calendar: calendar) else { return "\(start) – \(end)" }
        let sameYear = calendar.component(.year, from: s) == calendar.component(.year, from: e)
        let startText = sameYear ? s.formatted(.dateTime.month(.abbreviated).day()) : s.formatted(date: .abbreviated, time: .omitted)
        return "\(startText) – \(e.formatted(date: .abbreviated, time: .omitted))"
    }
}

extension PlanDates {
    /// True when the plan's inclusive date range contains `date`'s local day.
    public static func isActive(start: String, end: String, on date: Date, calendar: Calendar = .current) -> Bool {
        let today = key(date, calendar: calendar)
        return start <= today && today <= end
    }

    /// The plan active on `date`. Plans can't overlap (server rule), so there is at most one.
    public static func activePlan(in plans: [WorkoutPlanSummary], on date: Date, calendar: Calendar = .current) -> WorkoutPlanSummary? {
        plans.first { isActive(start: $0.startDate, end: $0.endDate, on: date, calendar: calendar) }
    }

    /// The weekday of `date` in `calendar`.
    public static func weekday(of date: Date, calendar: Calendar = .current) -> Weekday? {
        let n = calendar.component(.weekday, from: date)
        return Weekday.allCases.first { $0.calendarWeekday == n }
    }
}

/// A workout from the active plan, offered in Quick start ("In plan").
public struct PlanQuickStart: Identifiable, Equatable, Sendable {
    public var planId: String
    public var planName: String
    public var name: String
    public var schedule: PlanSchedule
    /// Scheduled for today by weekday ("times per week" workouts never are).
    public var isScheduledToday: Bool
    /// The workout to start: a local template (never sent; quick start copies only its exercises).
    public var workout: WorkoutInstance
    public var id: String { workout.id }

    /// The plan's workouts, today's scheduled ones first, then in plan order.
    public static func items(for plan: WorkoutPlan, on date: Date, calendar: Calendar = .current) -> [PlanQuickStart] {
        let today = PlanDates.weekday(of: date, calendar: calendar)
        return plan.workouts
            .filter { !$0.exercises.isEmpty }
            .sorted { $0.orderIndex < $1.orderIndex }
            .map { w in
                var scheduledToday = false
                if case .days(let days) = w.schedule, let today { scheduledToday = days.contains(today) }
                let exercises = w.exercises.sorted { $0.orderIndex < $1.orderIndex }.map(\.asWorkoutExercise)
                return PlanQuickStart(
                    planId: plan.planId, planName: plan.name, name: w.name, schedule: w.schedule,
                    isScheduledToday: scheduledToday,
                    workout: WorkoutInstance(workoutInstanceId: "plan-\(w.planWorkoutId)", status: .completed, startedAt: date, exercises: exercises)
                )
            }
            .enumerated()
            .sorted { ($0.element.isScheduledToday ? 0 : 1, $0.offset) < ($1.element.isScheduledToday ? 0 : 1, $1.offset) }
            .map(\.element)
    }
}

public enum PlanLimits {
    /// Technical ceiling so each save is one transaction (spec P6); not a product rule.
    public static let maxWorkouts = 45
    public static let maxExercisesPerWorkout = 50
    public static let maxSpanDays = 365
    public static let maxPlanName = 60
    public static let maxWorkoutName = 40
}

// MARK: - Heatmap

/// The plan's 30-day coverage heatmap, recalculated (debounced) as the plan changes.
@MainActor
@Observable
public final class PlanHeatmapModel {
    public private(set) var heatmap: PlanHeatmap = .empty
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?

    private let api: RookAPI
    private let sleep: Sleeper
    private var lastRequest: PlanHeatmapRequest?

    public init(api: RookAPI, sleep: @escaping Sleeper = systemSleeper) {
        self.api = api
        self.sleep = sleep
    }

    /// Call from `.task(id:)` so a newer change cancels the pending one; unchanged inputs send nothing.
    public func refresh(for request: PlanHeatmapRequest, debounce: Bool = true) async {
        guard request != lastRequest || errorMessage != nil else { return }
        if request.workouts.allSatisfy({ $0.exercises.isEmpty }) {
            heatmap = .empty
            lastRequest = request
            errorMessage = nil
            return
        }
        if debounce {
            do { try await sleep(WorkoutHeatmapModel.debounce) } catch { return }
        }
        guard !Task.isCancelled else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await api.fetchPlanHeatmap(request)
            guard !Task.isCancelled else { return }
            heatmap = result
            lastRequest = request
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = userMessage(for: error)
        }
    }
}

// MARK: - Builder

/// A plan workout being built or edited (exercises as `WorkoutExercise` so the builder editors apply).
public struct PlanWorkoutDraft: Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var schedule: PlanSchedule
    public var exercises: [WorkoutExercise]

    public init(id: UUID = UUID(), name: String = "", schedule: PlanSchedule = .days([]), exercises: [WorkoutExercise] = []) {
        self.id = id
        self.name = name
        self.schedule = schedule
        self.exercises = exercises
    }

    public init(_ workout: PlanWorkout) {
        self.init(name: workout.name, schedule: workout.schedule, exercises: workout.exercises.map(\.asWorkoutExercise))
    }

    public var planExercises: [PlanExercise] {
        exercises.enumerated().map { PlanExercise($0.element, orderIndex: $0.offset) }
    }
}

/// Edits one plan workout (in a sheet): name, schedule, exercises from the catalog or a past workout.
@MainActor
@Observable
public final class PlanWorkoutEditorModel {
    public enum ScheduleKind: String, CaseIterable, Identifiable, Sendable {
        case days, frequency
        public var id: String { rawValue }
        public var title: String { self == .days ? "Days" : "Times per week" }
    }

    public var name: String
    public var scheduleKind: ScheduleKind
    public var days: Set<Weekday>
    public var timesPerWeek: Int
    public private(set) var exercises: [WorkoutExercise]
    public let search: ExerciseSearchModel
    public let isNew: Bool
    private let id: UUID

    public init(draft: PlanWorkoutDraft?, api: RookAPI) {
        let d = draft ?? PlanWorkoutDraft()
        id = d.id
        isNew = draft == nil
        name = d.name
        exercises = d.exercises
        search = ExerciseSearchModel(api: api)
        switch d.schedule {
        case .days(let selected):
            scheduleKind = .days
            days = Set(selected)
            timesPerWeek = max(1, selected.count)
        case .frequency(let n):
            scheduleKind = .frequency
            days = []
            timesPerWeek = n
        }
    }

    public var schedule: PlanSchedule {
        scheduleKind == .days ? .days(days.sorted()) : .frequency(timesPerWeek: min(max(timesPerWeek, 1), 7))
    }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Why the workout can't be saved yet, or nil.
    public var validationMessage: String? {
        if trimmedName.isEmpty { return "Name this workout" }
        if trimmedName.count > PlanLimits.maxWorkoutName { return "Keep the name under \(PlanLimits.maxWorkoutName) characters" }
        if scheduleKind == .days && days.isEmpty { return "Pick at least one day" }
        if exercises.isEmpty { return "Add at least one exercise" }
        if exercises.count > PlanLimits.maxExercisesPerWorkout { return "A workout can have at most \(PlanLimits.maxExercisesPerWorkout) exercises" }
        return nil
    }

    public var canSave: Bool { validationMessage == nil }

    public var draft: PlanWorkoutDraft {
        PlanWorkoutDraft(id: id, name: trimmedName, schedule: schedule, exercises: exercises)
    }

    public func toggleDay(_ day: Weekday) {
        if days.contains(day) { days.remove(day) } else { days.insert(day) }
    }

    public func contains(_ exerciseId: String) -> Bool { exercises.contains { $0.exerciseId == exerciseId } }

    public func toggle(_ item: ExerciseCatalogItem) {
        if let index = exercises.firstIndex(where: { $0.exerciseId == item.exerciseId }) {
            exercises.remove(at: index)
        } else {
            exercises.append(WorkoutExercise(catalogItem: item, orderIndex: exercises.count))
        }
        renumber()
    }

    public func remove(at offsets: IndexSet) {
        exercises.removeOffsets(offsets)
        renumber()
    }

    public func move(from offsets: IndexSet, to destination: Int) {
        exercises.moveOffsets(offsets, to: destination)
        renumber()
    }

    public func setSets(_ value: Int, at index: Int) { update(index) { $0.sets = min(max(1, value), 20) } }
    public func setReps(_ value: Int, at index: Int) { update(index) { $0.reps = min(max(1, value), 100) } }
    public func setDuration(_ seconds: Int, at index: Int) { update(index) { $0.durationSeconds = min(max(5, seconds), 3600) } }

    /// Prefills exercises (and the name, if empty) from a past workout; skipped exercises are left out.
    public func loadPastWorkout(_ workout: WorkoutInstance) {
        exercises = BuilderModel.normalized(workout.orderedExercises.filter { !$0.skipped && !Sauna.isSauna($0) })
            .map { exercise in
                var e = exercise
                e.weight = nil
                e.notes = nil
                e.completedAt = nil
                return e
            }
        if trimmedName.isEmpty {
            name = String(WorkoutPresentation.title(for: workout).prefix(PlanLimits.maxWorkoutName))
        }
        renumber()
    }

    private func update(_ index: Int, _ body: (inout WorkoutExercise) -> Void) {
        guard exercises.indices.contains(index) else { return }
        body(&exercises[index])
    }

    private func renumber() {
        for i in exercises.indices { exercises[i].orderIndex = i }
    }
}

/// Creates or edits a plan: details, workouts and the live 30-day heatmap.
@MainActor
@Observable
public final class PlanBuilderModel {
    public var name: String
    public var startDate: Date {
        didSet {
            // Keep the end date on or after the start.
            if endDate < startDate { endDate = startDate }
        }
    }
    public var endDate: Date
    public private(set) var workouts: [PlanWorkoutDraft]
    public private(set) var isSaving = false
    public private(set) var saveError: String?
    public let heatmap: PlanHeatmapModel
    /// The plan being edited, or nil when creating.
    public let editingPlanId: String?

    private let api: RookAPI
    private let calendar: Calendar
    private let onSessionExpired: @MainActor () async -> Void

    public init(
        api: RookAPI,
        editing plan: WorkoutPlan? = nil,
        clock: Clock = .system,
        calendar: Calendar = .current,
        onSessionExpired: @escaping @MainActor () async -> Void
    ) {
        self.api = api
        self.calendar = calendar
        self.onSessionExpired = onSessionExpired
        self.heatmap = PlanHeatmapModel(api: api)
        let today = calendar.startOfDay(for: clock.now())
        if let plan {
            editingPlanId = plan.planId
            name = plan.name
            startDate = PlanDates.date(plan.startDate, calendar: calendar) ?? today
            endDate = PlanDates.date(plan.endDate, calendar: calendar) ?? today
            workouts = plan.workouts.sorted { $0.orderIndex < $1.orderIndex }.map(PlanWorkoutDraft.init)
        } else {
            editingPlanId = nil
            name = ""
            startDate = today
            endDate = calendar.date(byAdding: .day, value: 27, to: today) ?? today
            workouts = []
        }
    }

    public var isEditing: Bool { editingPlanId != nil }
    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var startKey: String { PlanDates.key(startDate, calendar: calendar) }
    public var endKey: String { PlanDates.key(endDate, calendar: calendar) }
    /// The latest end date allowed for the current start (start + 365 days).
    public var maxEndDate: Date { calendar.date(byAdding: .day, value: PlanLimits.maxSpanDays, to: startDate) ?? startDate }

    public var validationMessage: String? {
        if trimmedName.isEmpty { return "Give your plan a name" }
        if trimmedName.count > PlanLimits.maxPlanName { return "Keep the name under \(PlanLimits.maxPlanName) characters" }
        let span = PlanDates.days(from: startDate, to: endDate, calendar: calendar)
        if span < 0 { return "The end date must be on or after the start date" }
        if span > PlanLimits.maxSpanDays { return "A plan can be at most one year long" }
        if workouts.isEmpty { return "Add at least one workout" }
        if workouts.count > PlanLimits.maxWorkouts { return "A plan can have at most \(PlanLimits.maxWorkouts) workouts" }
        return nil
    }

    public var canSave: Bool { validationMessage == nil && !isSaving }

    /// What the heatmap is calculated from; used as the `.task(id:)` key.
    public var heatmapRequest: PlanHeatmapRequest {
        PlanHeatmapRequest(startDate: startKey, endDate: endKey, workouts: workouts.map { ($0.schedule, $0.planExercises) })
    }

    public func makeEditor(for draft: PlanWorkoutDraft?) -> PlanWorkoutEditorModel {
        PlanWorkoutEditorModel(draft: draft, api: api)
    }

    /// Adds a new workout or replaces the one with the same id.
    public func upsert(_ draft: PlanWorkoutDraft) {
        if let index = workouts.firstIndex(where: { $0.id == draft.id }) {
            workouts[index] = draft
        } else {
            workouts.append(draft)
        }
    }

    public func removeWorkouts(at offsets: IndexSet) { workouts.removeOffsets(offsets) }
    public func moveWorkouts(from offsets: IndexSet, to destination: Int) { workouts.moveOffsets(offsets, to: destination) }

    public var request: PlanRequest {
        PlanRequest(
            name: trimmedName, startDate: startKey, endDate: endKey,
            workouts: workouts.map { PlanRequest.Workout(name: $0.name, schedule: $0.schedule, exercises: $0.planExercises) }
        )
    }

    /// Creates or replaces the plan. Returns the saved plan, or nil (with `saveError` set).
    public func save() async -> WorkoutPlan? {
        guard canSave else { return nil }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            if let id = editingPlanId {
                return try await api.updatePlan(id: id, request)
            }
            return try await api.createPlan(request)
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return nil }
            saveError = userMessage(for: error)
            return nil
        }
    }
}

// MARK: - List and detail

/// The Profile screen's plans (card and the full list).
@MainActor
@Observable
public final class PlansListModel {
    public enum LoadState: Equatable { case loading, loaded, failed(String) }

    public private(set) var plans: [WorkoutPlanSummary] = []
    public private(set) var state: LoadState = .loading
    public private(set) var deleteError: String?

    private let api: RookAPI
    private let clock: Clock
    private let calendar: Calendar
    private let onSessionExpired: @MainActor () async -> Void

    public init(api: RookAPI, clock: Clock = .system, calendar: Calendar = .current, onSessionExpired: @escaping @MainActor () async -> Void) {
        self.api = api
        self.clock = clock
        self.calendar = calendar
        self.onSessionExpired = onSessionExpired
    }

    /// The plan active today, if any (only meaningful once `state == .loaded`).
    public var activePlan: WorkoutPlanSummary? {
        PlanDates.activePlan(in: plans, on: clock.now(), calendar: calendar)
    }

    public func load() async {
        if state != .loaded { state = .loading }
        do {
            plans = try await api.fetchPlans()
            state = .loaded
        } catch is CancellationError {
            return
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return }
            if state != .loaded { state = .failed(userMessage(for: error)) }
        }
    }

    /// Removes the plan optimistically; restores it if the server refuses.
    public func delete(_ planId: String) async {
        guard let index = plans.firstIndex(where: { $0.planId == planId }) else { return }
        let removed = plans.remove(at: index)
        deleteError = nil
        do {
            try await api.deletePlan(id: planId)
        } catch APIError.notFound {
            // Already gone.
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return }
            plans.insert(removed, at: min(index, plans.count))
            deleteError = userMessage(for: error)
        }
    }

    /// Reflects a delete made elsewhere (the detail screen).
    public func didDelete(_ planId: String) { plans.removeAll { $0.planId == planId } }

    /// Reflects a create/edit without refetching.
    public func didSave(_ plan: WorkoutPlan) {
        plans.removeAll { $0.planId == plan.planId }
        plans.append(plan.summary)
        plans.sort { $0.startDate > $1.startDate }
    }
}

/// One plan: its workouts and 30-day heatmap, with delete.
@MainActor
@Observable
public final class PlanDetailModel {
    public enum LoadState: Equatable { case loading, loaded, failed(String), deleted }

    public let planId: String
    public private(set) var plan: WorkoutPlan?
    public private(set) var state: LoadState = .loading
    public private(set) var isDeleting = false
    public private(set) var deleteError: String?
    public let heatmap: PlanHeatmapModel

    private let api: RookAPI
    private let onSessionExpired: @MainActor () async -> Void

    public init(planId: String, api: RookAPI, onSessionExpired: @escaping @MainActor () async -> Void) {
        self.planId = planId
        self.api = api
        self.onSessionExpired = onSessionExpired
        self.heatmap = PlanHeatmapModel(api: api)
    }

    public func load() async {
        if plan == nil { state = .loading }
        do {
            plan = try await api.fetchPlan(id: planId)
            state = .loaded
        } catch is CancellationError {
            return
        } catch APIError.notFound {
            state = .deleted
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return }
            if plan == nil { state = .failed(userMessage(for: error)) }
        }
    }

    public var heatmapRequest: PlanHeatmapRequest? {
        plan.map { p in
            PlanHeatmapRequest(startDate: p.startDate, endDate: p.endDate, workouts: p.workouts.map { ($0.schedule, $0.exercises) })
        }
    }

    public func didSave(_ updated: WorkoutPlan) {
        plan = updated
        state = .loaded
    }

    /// Deletes the plan; true on success (the screen then pops).
    public func delete() async -> Bool {
        isDeleting = true
        deleteError = nil
        defer { isDeleting = false }
        do {
            try await api.deletePlan(id: planId)
            state = .deleted
            return true
        } catch APIError.notFound {
            state = .deleted
            return true
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return false }
            deleteError = userMessage(for: error)
            return false
        }
    }
}

// `remove(atOffsets:)` / `move(fromOffsets:toOffset:)` live in SwiftUI, which this module doesn't import.
extension Array {
    mutating func removeOffsets(_ offsets: IndexSet) {
        for index in offsets.sorted(by: >) where indices.contains(index) { remove(at: index) }
    }

    /// Same semantics as SwiftUI's `move(fromOffsets:toOffset:)` (destination is in pre-move indices).
    mutating func moveOffsets(_ offsets: IndexSet, to destination: Int) {
        let moving = offsets.sorted().filter { indices.contains($0) }.map { self[$0] }
        let before = offsets.filter { $0 < destination }.count
        removeOffsets(offsets)
        insert(contentsOf: moving, at: Swift.min(Swift.max(destination - before, 0), count))
    }
}
