import Foundation

/// One of the 24 body segments on the muscle heatmap. Mirrors `HeatmapMuscle` in
/// `packages/lambdas/shared/src/enums.ts`; unknown values still decode (and are simply not drawn).
public struct HeatmapMuscle: OpenStringEnum, Identifiable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public var id: String { rawValue }

    public static let upperChest: Self = "upper_chest"
    public static let middleChest: Self = "middle_chest"
    public static let lowerChest: Self = "lower_chest"
    public static let frontDeltoids: Self = "front_deltoids"
    public static let sideDeltoids: Self = "side_deltoids"
    public static let rearDeltoids: Self = "rear_deltoids"
    public static let traps: Self = "traps"
    public static let lats: Self = "lats"
    public static let upperBack: Self = "upper_back"
    public static let lowerBack: Self = "lower_back"
    public static let biceps: Self = "biceps"
    public static let triceps: Self = "triceps"
    public static let forearms: Self = "forearms"
    public static let abs: Self = "abs"
    public static let obliques: Self = "obliques"
    public static let serratusAnterior: Self = "serratus_anterior"
    public static let glutes: Self = "glutes"
    public static let hipAbductors: Self = "hip_abductors"
    public static let hipFlexors: Self = "hip_flexors"
    public static let adductors: Self = "adductors"
    public static let quads: Self = "quads"
    public static let hamstrings: Self = "hamstrings"
    public static let calves: Self = "calves"
    public static let tibialisAnterior: Self = "tibialis_anterior"

    /// Every known muscle, in head-to-toe order.
    public static let allCases: [HeatmapMuscle] = [
        .upperChest, .middleChest, .lowerChest, .frontDeltoids, .sideDeltoids, .rearDeltoids, .traps, .lats,
        .upperBack, .lowerBack, .biceps, .triceps, .forearms, .abs, .obliques, .serratusAnterior, .glutes,
        .hipAbductors, .hipFlexors, .adductors, .quads, .hamstrings, .calves, .tibialisAnterior,
    ]

    public var displayName: String {
        switch self {
        case .upperChest: "Upper Chest"
        case .middleChest: "Middle Chest"
        case .lowerChest: "Lower Chest"
        case .frontDeltoids: "Front Deltoids"
        case .sideDeltoids: "Side Deltoids"
        case .rearDeltoids: "Rear Deltoids"
        case .traps: "Traps"
        case .lats: "Lats"
        case .upperBack: "Upper Back"
        case .lowerBack: "Lower Back"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Abs"
        case .obliques: "Obliques"
        case .serratusAnterior: "Serratus Anterior"
        case .glutes: "Glutes"
        case .hipAbductors: "Hip Abductors"
        case .hipFlexors: "Hip Flexors"
        case .adductors: "Adductors"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .calves: "Calves"
        case .tibialisAnterior: "Tibialis Anterior"
        default: rawValue.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

/// A muscle's heatmap score (1–100) and the weighted sets behind it. On the dashboard `sets` is the
/// weekly average (`weeklySets`); for a single workout it is the workout's total (`weightedSets`).
public struct MuscleScore: Decodable, Equatable, Hashable, Sendable {
    public var muscle: HeatmapMuscle
    public var score: Int
    public var sets: Double

    public init(muscle: HeatmapMuscle, score: Int, sets: Double) {
        self.muscle = muscle
        self.score = score
        self.sets = sets
    }

    private enum CodingKeys: String, CodingKey { case muscle, score, weeklySets, weightedSets }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        muscle = try c.decode(HeatmapMuscle.self, forKey: .muscle)
        score = try c.decode(Int.self, forKey: .score)
        sets = try c.decodeIfPresent(Double.self, forKey: .weeklySets)
            ?? c.decodeIfPresent(Double.self, forKey: .weightedSets)
            ?? 0
    }
}

/// Scores keyed by muscle, the shape the figure needs.
public protocol MuscleScoreList {
    var muscles: [MuscleScore] { get }
}

extension MuscleScoreList {
    public var scoresByMuscle: [HeatmapMuscle: MuscleScore] {
        Dictionary(muscles.map { ($0.muscle, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// `POST /heatmap/workout` response.
public struct WorkoutHeatmap: Decodable, Equatable, Sendable, MuscleScoreList {
    public var sessionTarget: Double
    public var muscles: [MuscleScore]
    public var unmappedExerciseIds: [String]

    public init(sessionTarget: Double = 6, muscles: [MuscleScore] = [], unmappedExerciseIds: [String] = []) {
        self.sessionTarget = sessionTarget
        self.muscles = muscles
        self.unmappedExerciseIds = unmappedExerciseIds
    }

    public static let empty = WorkoutHeatmap()

    private enum CodingKeys: String, CodingKey { case sessionTarget, muscles, unmappedExerciseIds }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionTarget = try c.decodeIfPresent(Double.self, forKey: .sessionTarget) ?? 6
        muscles = try c.decodeIfPresent([MuscleScore].self, forKey: .muscles) ?? []
        unmappedExerciseIds = try c.decodeIfPresent([String].self, forKey: .unmappedExerciseIds) ?? []
    }
}

/// One 30/60/90-day window of `GET /heatmap/me`.
public struct HeatmapRange: Decodable, Equatable, Sendable, MuscleScoreList {
    public var days: Int
    public var workoutCount: Int
    public var muscles: [MuscleScore]

    public init(days: Int, workoutCount: Int = 0, muscles: [MuscleScore] = []) {
        self.days = days
        self.workoutCount = workoutCount
        self.muscles = muscles
    }
}

/// `GET /heatmap/me` response: all three windows at once.
public struct DashboardHeatmap: Decodable, Equatable, Sendable {
    public var generatedAt: Date?
    public var weeklyTarget: Double
    /// Keyed by day count ("30", "60", "90").
    public var ranges: [String: HeatmapRange]

    public init(generatedAt: Date? = nil, weeklyTarget: Double = 10, ranges: [String: HeatmapRange] = [:]) {
        self.generatedAt = generatedAt
        self.weeklyTarget = weeklyTarget
        self.ranges = ranges
    }

    public func range(days: Int) -> HeatmapRange {
        ranges[String(days)] ?? HeatmapRange(days: days)
    }
}

/// `POST /heatmap/workout` request: the draft's exercises with only the fields the calculation reads.
public struct WorkoutHeatmapRequest: Encodable, Equatable, Hashable, Sendable {
    public struct Exercise: Encodable, Equatable, Hashable, Sendable {
        public var exerciseId: String
        public var modality: ExerciseModality
        public var sets: Int?
        public var reps: Int?
        public var durationSeconds: Int?
        public var skipped: Bool
    }

    public var exercises: [Exercise]

    public init(exercises: [WorkoutExercise]) {
        self.exercises = exercises.map {
            Exercise(
                exerciseId: $0.exerciseId, modality: $0.modality, sets: $0.sets, reps: $0.reps,
                durationSeconds: $0.durationSeconds, skipped: $0.skipped
            )
        }
    }
}
