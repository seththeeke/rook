import Foundation

// Workout plans (specs/workout-plan.md). Mirrors the plan types in `packages/lambdas/shared/src/models.ts`.

public enum Weekday: String, Codable, CaseIterable, Identifiable, Sendable, Comparable {
    case mon, tue, wed, thu, fri, sat, sun

    public var id: String { rawValue }

    /// One-letter label for day chips (M T W T F S S).
    public var letter: String {
        switch self {
        case .mon: "M"
        case .tue, .thu: "T"
        case .wed: "W"
        case .fri: "F"
        case .sat, .sun: "S"
        }
    }

    public var shortName: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    public var fullName: String {
        switch self {
        case .mon: "Monday"
        case .tue: "Tuesday"
        case .wed: "Wednesday"
        case .thu: "Thursday"
        case .fri: "Friday"
        case .sat: "Saturday"
        case .sun: "Sunday"
        }
    }

    /// `Calendar` weekday number (1 = Sunday … 7 = Saturday).
    public var calendarWeekday: Int {
        switch self {
        case .sun: 1
        case .mon: 2
        case .tue: 3
        case .wed: 4
        case .thu: 5
        case .fri: 6
        case .sat: 7
        }
    }

    private var order: Int { Self.allCases.firstIndex(of: self)! }
    public static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.order < rhs.order }
}

/// Assigned weekdays, or N times per week with no fixed days.
public enum PlanSchedule: Codable, Equatable, Hashable, Sendable {
    case days([Weekday])
    case frequency(timesPerWeek: Int)

    private enum CodingKeys: String, CodingKey { case type, days, timesPerWeek }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "frequency":
            self = .frequency(timesPerWeek: try c.decode(Int.self, forKey: .timesPerWeek))
        default:
            // Unknown weekday strings are dropped rather than failing the whole plan.
            let raw = try c.decodeIfPresent([String].self, forKey: .days) ?? []
            self = .days(raw.compactMap(Weekday.init(rawValue:)).sorted())
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .days(let days):
            try c.encode("days", forKey: .type)
            try c.encode(days.sorted(), forKey: .days)
        case .frequency(let n):
            try c.encode("frequency", forKey: .type)
            try c.encode(n, forKey: .timesPerWeek)
        }
    }

    /// "Mon · Wed · Fri", "Every day" or "3× per week".
    public var summary: String {
        switch self {
        case .days(let days):
            let sorted = days.sorted()
            if sorted.count == 7 { return "Every day" }
            return sorted.map(\.shortName).joined(separator: " · ")
        case .frequency(let n):
            return "\(n)× per week"
        }
    }
}

public struct PlanExercise: Codable, Equatable, Hashable, Sendable {
    public var exerciseId: String
    public var exerciseName: String
    public var modality: ExerciseModality
    public var sets: Int?
    public var reps: Int?
    public var durationSeconds: Int?
    public var orderIndex: Int

    public init(
        exerciseId: String, exerciseName: String, modality: ExerciseModality,
        sets: Int? = nil, reps: Int? = nil, durationSeconds: Int? = nil, orderIndex: Int = 0
    ) {
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.modality = modality
        self.sets = sets
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.orderIndex = orderIndex
    }

    public init(_ exercise: WorkoutExercise, orderIndex: Int) {
        self.init(
            exerciseId: exercise.exerciseId, exerciseName: exercise.exerciseName, modality: exercise.modality,
            sets: exercise.modality.isTimed ? nil : exercise.sets,
            reps: exercise.modality.isTimed ? nil : exercise.reps,
            durationSeconds: exercise.modality.isTimed ? exercise.durationSeconds : nil,
            orderIndex: orderIndex
        )
    }

    /// As a workout exercise (for the heatmap request and the shared exercise editors).
    public var asWorkoutExercise: WorkoutExercise {
        WorkoutExercise(
            exerciseId: exerciseId, exerciseName: exerciseName, modality: modality,
            sets: sets, reps: reps, durationSeconds: durationSeconds, orderIndex: orderIndex
        )
    }
}

public struct PlanWorkout: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var planWorkoutId: String
    public var orderIndex: Int
    public var name: String
    public var schedule: PlanSchedule
    public var exercises: [PlanExercise]
    public var id: String { planWorkoutId }

    public init(planWorkoutId: String, orderIndex: Int, name: String, schedule: PlanSchedule, exercises: [PlanExercise]) {
        self.planWorkoutId = planWorkoutId
        self.orderIndex = orderIndex
        self.name = name
        self.schedule = schedule
        self.exercises = exercises
    }
}

/// `GET /plans` item.
public struct WorkoutPlanSummary: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var planId: String
    public var name: String
    /// Day keys ("YYYY-MM-DD"), inclusive, in the user's calendar.
    public var startDate: String
    public var endDate: String
    public var workoutCount: Int
    public var createdAt: Date?
    public var updatedAt: Date?
    public var id: String { planId }

    public init(
        planId: String, name: String, startDate: String, endDate: String, workoutCount: Int,
        createdAt: Date? = nil, updatedAt: Date? = nil
    ) {
        self.planId = planId
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.workoutCount = workoutCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// `GET /plans/{planId}`, `POST /plans`, `PUT /plans/{planId}` response.
public struct WorkoutPlan: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var planId: String
    public var name: String
    public var startDate: String
    public var endDate: String
    public var workoutCount: Int
    public var createdAt: Date?
    public var updatedAt: Date?
    public var workouts: [PlanWorkout]
    public var id: String { planId }

    public init(
        planId: String, name: String, startDate: String, endDate: String, workouts: [PlanWorkout],
        createdAt: Date? = nil, updatedAt: Date? = nil
    ) {
        self.planId = planId
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.workoutCount = workouts.count
        self.workouts = workouts
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var summary: WorkoutPlanSummary {
        WorkoutPlanSummary(
            planId: planId, name: name, startDate: startDate, endDate: endDate,
            workoutCount: workoutCount, createdAt: createdAt, updatedAt: updatedAt
        )
    }
}

/// Body of `POST /plans` and `PUT /plans/{planId}`.
public struct PlanRequest: Encodable, Equatable, Sendable {
    public struct Workout: Encodable, Equatable, Sendable {
        public var name: String
        public var schedule: PlanSchedule
        public var exercises: [PlanExercise]

        public init(name: String, schedule: PlanSchedule, exercises: [PlanExercise]) {
            self.name = name
            self.schedule = schedule
            self.exercises = exercises
        }
    }

    public var name: String
    public var startDate: String
    public var endDate: String
    public var workouts: [Workout]

    public init(name: String, startDate: String, endDate: String, workouts: [Workout]) {
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.workouts = workouts
    }
}

/// Body of `POST /heatmap/plan`: only what the calculation reads.
public struct PlanHeatmapRequest: Encodable, Equatable, Hashable, Sendable {
    public struct Workout: Encodable, Equatable, Hashable, Sendable {
        public var schedule: PlanSchedule
        public var exercises: [WorkoutHeatmapRequest.Exercise]
    }

    public var startDate: String
    public var endDate: String
    public var workouts: [Workout]

    public init(startDate: String, endDate: String, workouts: [(schedule: PlanSchedule, exercises: [PlanExercise])]) {
        self.startDate = startDate
        self.endDate = endDate
        self.workouts = workouts.map { w in
            Workout(schedule: w.schedule, exercises: WorkoutHeatmapRequest(exercises: w.exercises.map(\.asWorkoutExercise)).exercises)
        }
    }
}

/// `POST /heatmap/plan` response: the plan's first 30 days.
public struct PlanHeatmap: Decodable, Equatable, Sendable, MuscleScoreList {
    public var days: Int
    public var weeklyTarget: Double
    /// Simulated sessions in the window (fractional with "times per week" schedules).
    public var sessionCount: Double
    public var muscles: [MuscleScore]
    public var unmappedExerciseIds: [String]

    public init(days: Int = 30, weeklyTarget: Double = 10, sessionCount: Double = 0, muscles: [MuscleScore] = [], unmappedExerciseIds: [String] = []) {
        self.days = days
        self.weeklyTarget = weeklyTarget
        self.sessionCount = sessionCount
        self.muscles = muscles
        self.unmappedExerciseIds = unmappedExerciseIds
    }

    public static let empty = PlanHeatmap()

    private enum CodingKeys: String, CodingKey { case days, weeklyTarget, sessionCount, muscles, unmappedExerciseIds }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent(Int.self, forKey: .days) ?? 30
        weeklyTarget = try c.decodeIfPresent(Double.self, forKey: .weeklyTarget) ?? 10
        sessionCount = try c.decodeIfPresent(Double.self, forKey: .sessionCount) ?? 0
        muscles = try c.decodeIfPresent([MuscleScore].self, forKey: .muscles) ?? []
        unmappedExerciseIds = try c.decodeIfPresent([String].self, forKey: .unmappedExerciseIds) ?? []
    }
}
