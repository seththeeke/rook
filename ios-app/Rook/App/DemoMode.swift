#if DEBUG
import Foundation
import RookAuth
import RookFeatures
import RookModels
import RookNetworking
import RookSession
import RookWidgetData
import WidgetKit

/// Debug-only demo mode for marketing and App Store screenshots: launch with `-RookDemoMode` and the app
/// runs signed in against realistic local data (about 16 weeks of progressive training), with no network.
/// The real Live Activity and widgets still run, fed by this data. Compiled out of Release builds.
enum DemoMode {
    static var isEnabled: Bool { ProcessInfo.processInfo.arguments.contains("-RookDemoMode") }
}

extension AppDependencies {
    @MainActor
    static func demo(configuration: AppConfiguration) -> AppDependencies {
        let data = DemoData(now: Date())
        return AppDependencies(
            configuration: configuration,
            auth: DemoAuth(),
            api: DemoAPI(data: data),
            aiStream: DemoAIStream(data: data),
            sessionStore: MemorySessionStore(),
            biometrics: DemoBiometrics(),
            preferences: DemoPreferences(),
            stepCounter: DemoSteps(),
            widgetSync: WidgetSync(store: .shared) { WidgetCenter.shared.reloadAllTimelines() }
        )
    }
}

// MARK: - Data

/// Deterministic sample history: Push / Pull / Legs / Upper, steadily getting stronger.
struct DemoData: Sendable {
    struct Lift: Sendable {
        let id: String
        let name: String
        let muscle: String
        let equipment: String
        var modality: ExerciseModality = .setsReps
        let sets: Int
        let reps: Int
        /// Weight 16 weeks ago and gain per week (lbs). Zero for bodyweight / timed work.
        let start: Double
        let perWeek: Double
        var duration: Int? = nil
    }

    static let lifts: [Lift] = [
        Lift(id: "bench-press", name: "Barbell Bench Press", muscle: "chest", equipment: "barbell", sets: 4, reps: 6, start: 155, perWeek: 2.5),
        Lift(id: "overhead-press", name: "Overhead Press", muscle: "shoulders", equipment: "barbell", sets: 3, reps: 8, start: 85, perWeek: 1.25),
        Lift(id: "incline-db-press", name: "Incline Dumbbell Press", muscle: "chest", equipment: "dumbbell", sets: 3, reps: 10, start: 45, perWeek: 1),
        Lift(id: "lateral-raise", name: "Lateral Raise", muscle: "shoulders", equipment: "dumbbell", sets: 3, reps: 15, start: 15, perWeek: 0.3),
        Lift(id: "tricep-pushdown", name: "Tricep Pushdown", muscle: "triceps", equipment: "cable", sets: 3, reps: 12, start: 45, perWeek: 1),
        Lift(id: "deadlift", name: "Deadlift", muscle: "back", equipment: "barbell", sets: 3, reps: 5, start: 225, perWeek: 5),
        Lift(id: "barbell-row", name: "Barbell Row", muscle: "back", equipment: "barbell", sets: 4, reps: 8, start: 125, perWeek: 2.5),
        Lift(id: "lat-pulldown", name: "Lat Pulldown", muscle: "back", equipment: "cable", sets: 3, reps: 10, start: 110, perWeek: 2),
        Lift(id: "db-curl", name: "Dumbbell Curl", muscle: "biceps", equipment: "dumbbell", sets: 3, reps: 12, start: 25, perWeek: 0.6),
        Lift(id: "back-squat", name: "Back Squat", muscle: "legs", equipment: "barbell", sets: 4, reps: 6, start: 185, perWeek: 5),
        Lift(id: "romanian-deadlift", name: "Romanian Deadlift", muscle: "legs", equipment: "barbell", sets: 3, reps: 8, start: 145, perWeek: 2.5),
        Lift(id: "leg-press", name: "Leg Press", muscle: "legs", equipment: "machine", sets: 3, reps: 12, start: 270, perWeek: 7.5),
        Lift(id: "pull-up", name: "Pull-Up", muscle: "back", equipment: "bodyweight", sets: 3, reps: 8, start: 0, perWeek: 0),
        Lift(id: "plank", name: "Plank", muscle: "core", equipment: "bodyweight", modality: .duration, sets: 3, reps: 1, start: 0, perWeek: 0, duration: 60),
    ]

    static let plans: [(name: String, lifts: [String])] = [
        ("Push", ["bench-press", "overhead-press", "incline-db-press", "lateral-raise", "tricep-pushdown"]),
        ("Pull", ["deadlift", "barbell-row", "lat-pulldown", "pull-up", "db-curl"]),
        ("Legs", ["back-squat", "romanian-deadlift", "leg-press", "plank"]),
        ("Upper", ["bench-press", "barbell-row", "overhead-press", "lat-pulldown"]),
    ]

    static let gym = Gym(gymId: "demo-gym", name: "Iron Works Gym", equipmentTypes: EquipmentType.allCases.map(\.rawValue))

    let now: Date
    let workouts: [WorkoutInstance]

    init(now: Date) {
        self.now = now
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Every day of the past week (a 6-day streak), then four days a week back to 16 weeks.
        let daysAgo = Array(1...6) + (7...112).filter { [1, 2, 4, 6].contains($0 % 7) }
        var workouts: [WorkoutInstance] = []
        for (index, ago) in daysAgo.enumerated() {
            let plan = Self.plans[index % Self.plans.count]
            let weeksIn = Double(112 - ago) / 7
            // Finish times vary between 6 and 8 pm.
            let finished = calendar.date(byAdding: .minute, value: 18 * 60 + (ago * 37) % 120, to: calendar.date(byAdding: .day, value: -ago, to: today)!)!
            let minutes = 45 + (ago * 13) % 25
            let exercises = plan.lifts.enumerated().map { order, id in
                let lift = Self.lifts.first { $0.id == id }!
                return WorkoutExercise(
                    exerciseId: lift.id, exerciseName: lift.name, modality: lift.modality,
                    sets: lift.sets, reps: lift.modality == .duration ? nil : lift.reps + (lift.start == 0 ? Int(weeksIn / 4) : 0),
                    durationSeconds: lift.duration.map { $0 + Int(weeksIn) * 5 },
                    weight: Self.weight(lift, weeksIn: weeksIn, ago: ago), weightUnit: .lbs,
                    completedAt: finished, orderIndex: order
                )
            }
            workouts.append(WorkoutInstance(
                workoutInstanceId: "demo-\(ago)", status: .completed, source: index % 3 == 0 ? .aiGenerated : .manual,
                startedAt: finished.addingTimeInterval(TimeInterval(-minutes * 60)), completedAt: finished,
                durationMinutes: minutes, totalVolume: exercises.reduce(0) { $0 + $1.volume },
                gymId: Self.gym.gymId, gymName: Self.gym.name, exercises: exercises
            ))
        }
        // A few sauna sessions after training.
        for ago in [3, 10, 17, 24] {
            let finished = calendar.date(byAdding: .minute, value: 20 * 60 + 30, to: calendar.date(byAdding: .day, value: -ago, to: today)!)!
            workouts.append(WorkoutInstance(
                workoutInstanceId: "demo-sauna-\(ago)", status: .completed, source: .manual,
                startedAt: finished.addingTimeInterval(-20 * 60), completedAt: finished, durationMinutes: 20, totalVolume: 0,
                gymId: Self.gym.gymId, gymName: Self.gym.name,
                exercises: [WorkoutExercise(exerciseId: Sauna.exerciseId, exerciseName: Sauna.exerciseName, modality: .duration, durationSeconds: 20 * 60, completedAt: finished)]
            ))
        }
        self.workouts = workouts.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    /// Progressive weight rounded to 5 lbs (2.5 for light dumbbells), with the odd off day early on; the
    /// last three weeks only climb, so recent changes read as progress.
    static func weight(_ lift: Lift, weeksIn: Double, ago: Int) -> Double {
        guard lift.start > 0 else { return 0 }
        let step = lift.start < 50 ? 2.5 : 5
        let wobble = ago <= 21 ? 0 : [0, 0, -1, 0, 1][ago % 5] * step
        // This week's sessions are a step up, so Recent Exercises shows progress since last time.
        let bump = ago <= 6 ? step : 0
        return ((lift.start + lift.perWeek * weeksIn + wobble) / step).rounded() * step + bump
    }

    var catalog: [ExerciseCatalogItem] {
        Self.lifts.map {
            ExerciseCatalogItem(
                exerciseId: $0.id, name: $0.name, muscleGroups: [$0.muscle], muscleGroup: $0.muscle,
                equipment: [$0.equipment], equipmentPrimary: $0.equipment, modality: $0.modality,
                defaultSets: $0.sets, defaultReps: $0.reps, defaultDurationSeconds: $0.duration
            )
        }
    }

    func sessions(_ exerciseId: String) -> [ExerciseSession] {
        workouts.reversed().compactMap { workout in
            guard let ex = workout.exercises.first(where: { $0.exerciseId == exerciseId }), let at = workout.completedAt else { return nil }
            return ExerciseSession(
                completedAt: at, workoutInstanceId: workout.id, modality: ex.modality, weight: ex.weight ?? 0,
                weightUnit: .lbs, sets: ex.sets, reps: ex.reps, durationSeconds: ex.durationSeconds
            )
        }
    }

    var exerciseMetrics: [ExerciseMetricsSummary] {
        Self.lifts.map { lift in
            let all = sessions(lift.id)
            let last = all.last
            return ExerciseMetricsSummary(
                exerciseId: lift.id, exerciseName: lift.name, totalSessions: all.count,
                maxWeight: all.map(\.weight).max() ?? 0, maxWeightUnit: .lbs,
                lastPerformedDate: last.map { Self.dayKey($0.completedAt) }, lastPerformedAt: last?.completedAt,
                lastUsedWeight: last?.weight, lastUsedWeightUnit: .lbs,
                recentSessions: all.suffix(10).map {
                    RecentSession(completedAt: $0.completedAt, weight: $0.weight, weightUnit: .lbs, reps: $0.reps, durationSeconds: $0.durationSeconds)
                }
            )
        }
    }

    var globalMetrics: GlobalMetrics {
        let dates = workouts.compactMap(\.completedAt)
        func within(_ days: Double) -> Int { dates.filter { now.timeIntervalSince($0) <= days * 86_400 }.count }
        return GlobalMetrics(
            totalWorkouts: workouts.count, currentStreak: 6, longestStreak: 11,
            lastWorkoutDate: dates.first.map(Self.dayKey),
            workoutsLast30: within(30), workoutsLast90: within(90), workoutsLast180: within(180),
            totalVolumeAllTime: workouts.compactMap(\.totalVolume).reduce(0, +),
            completedDates: dates.map(Self.dayKey), updatedAt: now
        )
    }

    /// The AI builder's answer for any prompt: today's push day, at the weights last used.
    var generatedWorkout: [WorkoutExercise] {
        let metrics = exerciseMetrics
        return ["bench-press", "incline-db-press", "overhead-press", "lateral-raise", "tricep-pushdown"].enumerated().map { order, id in
            let lift = Self.lifts.first { $0.id == id }!
            let last = metrics.first { $0.exerciseId == id }
            return WorkoutExercise(
                exerciseId: id, exerciseName: lift.name, modality: lift.modality, sets: lift.sets, reps: lift.reps,
                weight: last?.lastUsedWeight, weightUnit: .lbs, orderIndex: order,
                lastUsedWeight: last?.lastUsedWeight, lastUsedWeightUnit: .lbs, lastPerformedDate: last?.lastPerformedDate
            )
        }
    }

    static func dayKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

// MARK: - Muscle heatmap

/// Local copy of the server's heatmap math (specs/muscle-heatmap-spec.md, Algorithm) over the demo lifts,
/// so the dashboard and Review Workout heatmaps look real without a network.
extension DemoData {
    static let muscleTargets: [String: [(HeatmapMuscle, Double)]] = [
        "bench-press": [(.middleChest, 1), (.frontDeltoids, 0.33), (.triceps, 0.33)],
        "overhead-press": [(.frontDeltoids, 1), (.sideDeltoids, 0.33), (.triceps, 0.33), (.upperChest, 0.33), (.traps, 0.33)],
        "incline-db-press": [(.upperChest, 1), (.frontDeltoids, 0.33), (.triceps, 0.33)],
        "lateral-raise": [(.sideDeltoids, 1), (.traps, 0.33)],
        "tricep-pushdown": [(.triceps, 1)],
        "deadlift": [(.lowerBack, 1), (.glutes, 1), (.hamstrings, 1), (.quads, 0.33), (.traps, 0.33), (.upperBack, 0.33), (.lats, 0.33), (.forearms, 0.33)],
        "barbell-row": [(.upperBack, 1), (.lats, 1), (.rearDeltoids, 0.33), (.biceps, 0.33), (.lowerBack, 0.33), (.forearms, 0.33)],
        "lat-pulldown": [(.lats, 1), (.biceps, 0.33), (.upperBack, 0.33), (.rearDeltoids, 0.33)],
        "db-curl": [(.biceps, 1), (.forearms, 0.33)],
        "back-squat": [(.quads, 1), (.glutes, 1), (.adductors, 0.33), (.lowerBack, 0.33)],
        "romanian-deadlift": [(.hamstrings, 1), (.glutes, 1), (.lowerBack, 0.33), (.forearms, 0.33)],
        "leg-press": [(.quads, 1), (.glutes, 0.33), (.adductors, 0.33)],
        "pull-up": [(.lats, 1), (.biceps, 0.33), (.upperBack, 0.33), (.forearms, 0.33)],
        "plank": [(.abs, 1), (.obliques, 0.33), (.frontDeltoids, 0.33)],
    ]

    static func load(_ exercises: [WorkoutExercise]) -> [HeatmapMuscle: Double] {
        var load: [HeatmapMuscle: Double] = [:]
        for exercise in exercises where !exercise.skipped {
            guard let targets = muscleTargets[exercise.exerciseId] else { continue }
            let sets: Double
            if exercise.modality == .duration {
                sets = Double(exercise.sets ?? 1)
            } else {
                let reps = exercise.reps ?? 8
                sets = Double(exercise.sets ?? 0) * ((reps < 6 || reps > 30) ? 0.75 : 1)
            }
            for (muscle, weight) in targets { load[muscle, default: 0] += sets * weight }
        }
        return load
    }

    static func scores(_ load: [HeatmapMuscle: Double], target: Double) -> [MuscleScore] {
        load.filter { $0.value > 0 }
            .map { MuscleScore(muscle: $0.key, score: min(100, max(1, Int((100 * $0.value / target).rounded()))), sets: ($0.value * 100).rounded() / 100) }
            .sorted { $0.score > $1.score }
    }

    /// Approximates the server: each workout's load × its sessions per week, against 10 sets/week.
    static func planHeatmap(_ request: PlanHeatmapRequest) -> PlanHeatmap {
        var weekly: [HeatmapMuscle: Double] = [:]
        var perWeekTotal = 0.0
        for workout in request.workouts {
            let perWeek: Double
            switch workout.schedule {
            case .days(let days): perWeek = Double(days.count)
            case .frequency(let n): perWeek = Double(n)
            }
            perWeekTotal += perWeek
            let exercises = workout.exercises.enumerated().map { i, e in
                WorkoutExercise(exerciseId: e.exerciseId, exerciseName: e.exerciseId, modality: e.modality, sets: e.sets, reps: e.reps, durationSeconds: e.durationSeconds, orderIndex: i)
            }
            for (muscle, value) in load(exercises) { weekly[muscle, default: 0] += value * perWeek }
        }
        return PlanHeatmap(sessionCount: (perWeekTotal * 30 / 7 * 10).rounded() / 10, muscles: scores(weekly, target: 10))
    }

    static func plan(id: String, _ request: PlanRequest) -> WorkoutPlan {
        WorkoutPlan(
            planId: id, name: request.name, startDate: request.startDate, endDate: request.endDate,
            workouts: request.workouts.enumerated().map { i, w in
                PlanWorkout(planWorkoutId: UUID().uuidString.lowercased(), orderIndex: i, name: w.name, schedule: w.schedule, exercises: w.exercises)
            },
            createdAt: Date(), updatedAt: Date()
        )
    }

    static func workoutHeatmap(_ exercises: [WorkoutExercise]) -> WorkoutHeatmap {
        WorkoutHeatmap(sessionTarget: 6, muscles: scores(load(exercises), target: 6))
    }

    var dashboardHeatmap: DashboardHeatmap {
        var ranges: [String: HeatmapRange] = [:]
        for days in [30, 60, 90] {
            let start = now.addingTimeInterval(-Double(days) * 86_400)
            let inRange = workouts.filter { ($0.completedAt ?? .distantPast) >= start }
            var total: [HeatmapMuscle: Double] = [:]
            for workout in inRange {
                for (muscle, sets) in Self.load(workout.exercises) { total[muscle, default: 0] += sets }
            }
            let weekly = total.mapValues { $0 / (Double(days) / 7) }
            ranges[String(days)] = HeatmapRange(days: days, workoutCount: inRange.count, muscles: Self.scores(weekly, target: 10))
        }
        return DashboardHeatmap(generatedAt: now, weeklyTarget: 10, ranges: ranges)
    }
}

// MARK: - Fakes

actor DemoAPI: RookAPI {
    private let data: DemoData
    private var profile: UserProfile
    private var active: [String: WorkoutInstance] = [:]
    private var gyms: [Gym] = [DemoData.gym]
    private var plans: [String: WorkoutPlan] = [:]

    init(data: DemoData) {
        self.data = data
        self.profile = UserProfile(
            userId: "demo-user", email: "alex@example.com", username: "alexlifts", displayName: "Alex Rivera",
            weightUnit: .lbs, defaultGymId: DemoData.gym.gymId,
            onboardingCompletedAt: data.now.addingTimeInterval(-200 * 86_400), createdAt: data.now.addingTimeInterval(-200 * 86_400),
            termsAcceptedVersion: LegalDocuments.termsVersion, termsAcceptedAt: data.now, aiConsentGranted: true, aiConsentUpdatedAt: data.now
        )
    }

    func fetchProfile() async throws -> UserProfile { profile }
    func updateProfile(_ update: UserProfileUpdate) async throws -> UserProfile {
        if let unit = update.weightUnit { profile.weightUnit = unit }
        if let gym = update.defaultGymId { profile.defaultGymId = gym }
        if let consent = update.aiDataConsent { profile.aiConsentGranted = consent }
        if let version = update.acceptTermsVersion { profile.termsAcceptedVersion = version }
        return profile
    }
    func deleteAccount() async throws {}
    func fetchGyms() async throws -> GymsListResponse { GymsListResponse(gyms: gyms, defaultGymId: profile.defaultGymId) }
    func createGym(_ request: CreateGymRequest) async throws -> Gym {
        let gym = Gym(gymId: "demo-gym-\(UUID().uuidString.prefix(6))", name: request.name, equipmentTypes: request.equipmentTypes)
        gyms.append(gym)
        return gym
    }
    func updateGym(id: String, _ request: UpdateGymRequest) async throws -> Gym {
        guard let index = gyms.firstIndex(where: { $0.gymId == id }) else { throw APIError.notFound("Gym") }
        if let name = request.name { gyms[index].name = name }
        if let equipment = request.equipmentTypes { gyms[index].equipmentTypes = equipment }
        return gyms[index]
    }
    func deleteGym(id: String) async throws {
        gyms.removeAll { $0.gymId == id }
        if profile.defaultGymId == id { profile.defaultGymId = nil }
    }
    func fetchGlobalMetrics() async throws -> GlobalMetrics { data.globalMetrics }
    func fetchExerciseMetrics() async throws -> [ExerciseMetricsSummary] { data.exerciseMetrics }
    func fetchExerciseSessions(exerciseId: String) async throws -> [ExerciseSession] { data.sessions(exerciseId) }
    func fetchExercises(muscleGroup: String?, search: String?) async throws -> [ExerciseCatalogItem] {
        data.catalog.filter { item in
            (muscleGroup == nil || item.muscleGroup == muscleGroup)
                && (search.map { item.name.localizedCaseInsensitiveContains($0) } ?? true)
        }
    }
    func fetchDashboardHeatmap() async throws -> DashboardHeatmap { data.dashboardHeatmap }
    func fetchWorkoutHeatmap(_ exercises: [WorkoutExercise]) async throws -> WorkoutHeatmap {
        DemoData.workoutHeatmap(exercises)
    }
    func fetchPlanHeatmap(_ request: PlanHeatmapRequest) async throws -> PlanHeatmap {
        DemoData.planHeatmap(request)
    }
    func fetchPlans() async throws -> [WorkoutPlanSummary] {
        plans.values.map(\.summary).sorted { $0.startDate > $1.startDate }
    }
    func fetchPlan(id: String) async throws -> WorkoutPlan {
        guard let plan = plans[id] else { throw APIError.notFound("Plan") }
        return plan
    }
    func createPlan(_ request: PlanRequest) async throws -> WorkoutPlan {
        let plan = DemoData.plan(id: UUID().uuidString.lowercased(), request)
        plans[plan.planId] = plan
        return plan
    }
    func updatePlan(id: String, _ request: PlanRequest) async throws -> WorkoutPlan {
        guard let existing = plans[id] else { throw APIError.notFound("Plan") }
        var plan = DemoData.plan(id: id, request)
        plan.createdAt = existing.createdAt
        plans[id] = plan
        return plan
    }
    func deletePlan(id: String) async throws { plans[id] = nil }
    func fetchWorkouts(limit: Int, nextToken: String?) async throws -> WorkoutListPage {
        WorkoutListPage(items: nextToken == nil ? data.workouts : [], nextToken: nil)
    }
    func fetchWorkout(id: String) async throws -> WorkoutInstance {
        if let workout = active[id] ?? data.workouts.first(where: { $0.id == id }) { return workout }
        throw APIError.notFound("Workout")
    }
    func createWorkout(_ request: CreateWorkoutRequest) async throws -> WorkoutInstance {
        let workout = WorkoutInstance(
            workoutInstanceId: "demo-active-\(UUID().uuidString.prefix(8))", status: .inProgress, source: request.source,
            startedAt: Date(), gymId: request.gymId, gymName: request.gymName, exercises: request.exercises
        )
        active[workout.id] = workout
        return workout
    }
    func updateWorkout(id: String, _ request: UpdateWorkoutRequest) async throws -> WorkoutInstance {
        guard var workout = active[id] else { throw APIError.notFound("Workout") }
        if let status = request.status { workout.status = status }
        if let exercises = request.exercises { workout.exercises = exercises }
        if request.status == .completed { workout.completedAt = Date() }
        active[id] = workout
        return workout
    }
}

struct DemoAIStream: AIWorkoutStreaming {
    let data: DemoData

    func generate(_ request: AIGenerateRequest) -> AsyncThrowingStream<AIStreamEvent, Error> { stream(data.generatedWorkout) }
    func regenerate(_ request: AIRegenerateRequest) -> AsyncThrowingStream<AIStreamEvent, Error> { stream(data.generatedWorkout) }

    private func stream(_ result: [WorkoutExercise]) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let steps = [
                    ("analyzing_goals", "Reviewing your goals"),
                    ("reviewing_history", "Checking your recent workouts"),
                    ("scanning_catalog", "Finding exercises for your gym"),
                    ("balancing_muscles", "Balancing muscle groups"),
                    ("optimizing_structure", "Setting sets, reps and weights"),
                ]
                for (step, message) in steps {
                    continuation.yield(.progress(step: step, message: message))
                    try? await Task.sleep(for: .milliseconds(700))
                }
                continuation.yield(.complete(result))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

final class DemoAuth: AuthService {
    func idToken(forceRefresh: Bool) async throws -> String { "demo" }
    func hasSession() async -> Bool { true }
    func signIn(email: String, password: String) async throws -> SignInOutcome { .signedIn }
    func signUp(email: String, password: String) async throws {}
    func confirmSignUp(email: String, code: String) async throws {}
    func resendSignUpCode(email: String) async throws {}
    func resetPassword(email: String) async throws {}
    func confirmResetPassword(email: String, newPassword: String, code: String) async throws {}
    func signOut() async {}
}

struct DemoBiometrics: BiometricAuthenticating {
    func availableBiometry() -> BiometryKind? { nil }
    func authenticate(reason: String) async -> Bool { true }
}

final class DemoPreferences: AppPreferences, @unchecked Sendable {
    var biometricUnlockEnabled = false
}

struct DemoSteps: StepCounting {
    var access: StepAccess { .available }
    func steps(from start: Date, to end: Date) async throws -> Int { 8_432 }
    func stepUpdates(from start: Date) -> AsyncStream<Int> {
        AsyncStream { continuation in continuation.yield(8_432) }
    }
}

final class MemorySessionStore: SessionStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var state: WorkoutSessionState?

    func load() -> WorkoutSessionState? { lock.withLock { state } }
    func save(_ state: WorkoutSessionState) throws { lock.withLock { self.state = state } }
    func clear() throws { lock.withLock { state = nil } }
}
#endif
