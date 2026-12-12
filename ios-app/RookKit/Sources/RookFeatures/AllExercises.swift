import Foundation
import Observation
import RookModels
import RookNetworking

/// "View All Exercises": every exercise the user has performed with its latest figure, filtered in memory
/// by text and muscle group. Rows come from the dashboard's exercise metrics (no extra request); muscle
/// groups come from the catalog, and the chips are hidden if it can't be loaded.
@MainActor
@Observable
public final class AllExercisesModel {
    public typealias Row = DashboardModel.RecentExercise

    public var query = ""
    public var muscleGroup: String?
    public let exercises: [Row]
    public private(set) var muscleGroupById: [String: String] = [:]

    private let api: RookAPI

    public init(exercises: [Row], api: RookAPI) {
        self.exercises = exercises
        self.api = api
    }

    public func loadMuscleGroups() async {
        guard muscleGroupById.isEmpty else { return }
        guard let catalog = try? await api.fetchExercises(muscleGroup: nil, search: nil) else { return }
        muscleGroupById = Dictionary(
            catalog.compactMap { item in (item.muscleGroup ?? item.muscleGroups?.first).map { (item.exerciseId, $0) } },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// Muscle-group chips for groups the user has actually trained, in the catalog's order.
    public var availableGroups: [(value: String, label: String)] {
        let present = Set(exercises.compactMap { muscleGroupById[$0.id] })
        return ExerciseSearchModel.muscleGroups.filter { present.contains($0.value) }
    }

    public var filtered: [Row] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return exercises.filter { row in
            (muscleGroup == nil || muscleGroupById[row.id] == muscleGroup)
                && (text.isEmpty || row.exerciseName.localizedCaseInsensitiveContains(text))
        }
    }
}
