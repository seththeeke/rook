import Foundation
import RookModels

/// Every backend operation the app performs, as one protocol so feature models can be tested
/// against a fake. `LiveRookAPI` is the production implementation over `APIClient`.
public protocol RookAPI: Sendable {
    func fetchProfile() async throws -> UserProfile
    func updateProfile(_ update: UserProfileUpdate) async throws -> UserProfile
    func deleteAccount() async throws

    func fetchGyms() async throws -> GymsListResponse
    func createGym(_ request: CreateGymRequest) async throws -> Gym
    func updateGym(id: String, _ request: UpdateGymRequest) async throws -> Gym
    func deleteGym(id: String) async throws

    /// Global metrics, or `.empty` for users who haven't completed a workout (server returns 404).
    func fetchGlobalMetrics() async throws -> GlobalMetrics
    func fetchExerciseMetrics() async throws -> [ExerciseMetricsSummary]
    /// Every completed session of one exercise, oldest first.
    func fetchExerciseSessions(exerciseId: String) async throws -> [ExerciseSession]

    /// 30/60/90-day muscle heatmaps for the dashboard.
    func fetchDashboardHeatmap() async throws -> DashboardHeatmap
    /// Muscle heatmap of a draft workout's exercises.
    func fetchWorkoutHeatmap(_ exercises: [WorkoutExercise]) async throws -> WorkoutHeatmap

    /// 30-day coverage heatmap of a plan.
    func fetchPlanHeatmap(_ request: PlanHeatmapRequest) async throws -> PlanHeatmap

    func fetchPlans() async throws -> [WorkoutPlanSummary]
    func fetchPlan(id: String) async throws -> WorkoutPlan
    func createPlan(_ request: PlanRequest) async throws -> WorkoutPlan
    func updatePlan(id: String, _ request: PlanRequest) async throws -> WorkoutPlan
    func deletePlan(id: String) async throws

    func fetchExercises(muscleGroup: String?, search: String?) async throws -> [ExerciseCatalogItem]

    func fetchWorkouts(limit: Int, nextToken: String?) async throws -> WorkoutListPage
    func fetchWorkout(id: String) async throws -> WorkoutInstance
    func createWorkout(_ request: CreateWorkoutRequest) async throws -> WorkoutInstance
    func updateWorkout(id: String, _ request: UpdateWorkoutRequest) async throws -> WorkoutInstance
}

public final class LiveRookAPI: RookAPI {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func fetchProfile() async throws -> UserProfile { try await client.send(Endpoints.getMe) }
    public func updateProfile(_ update: UserProfileUpdate) async throws -> UserProfile {
        try await client.send(Endpoints.updateMe(update))
    }
    public func deleteAccount() async throws { _ = try await client.send(Endpoints.deleteMe) }

    public func fetchGyms() async throws -> GymsListResponse { try await client.send(Endpoints.listGyms) }
    public func createGym(_ request: CreateGymRequest) async throws -> Gym {
        try await client.send(Endpoints.createGym(request))
    }
    public func updateGym(id: String, _ request: UpdateGymRequest) async throws -> Gym {
        try await client.send(Endpoints.updateGym(id: id, request))
    }
    public func deleteGym(id: String) async throws { _ = try await client.send(Endpoints.deleteGym(id: id)) }

    public func fetchGlobalMetrics() async throws -> GlobalMetrics {
        do {
            return try await client.send(Endpoints.globalMetrics)
        } catch APIError.notFound {
            return .empty
        }
    }
    public func fetchExerciseMetrics() async throws -> [ExerciseMetricsSummary] {
        try await client.send(Endpoints.exerciseMetrics)
    }
    public func fetchExerciseSessions(exerciseId: String) async throws -> [ExerciseSession] {
        try await client.send(Endpoints.exerciseSessions(exerciseId: exerciseId)).sessions
    }

    public func fetchDashboardHeatmap() async throws -> DashboardHeatmap {
        try await client.send(Endpoints.dashboardHeatmap)
    }
    public func fetchWorkoutHeatmap(_ exercises: [WorkoutExercise]) async throws -> WorkoutHeatmap {
        try await client.send(Endpoints.workoutHeatmap(WorkoutHeatmapRequest(exercises: exercises)))
    }

    public func fetchPlanHeatmap(_ request: PlanHeatmapRequest) async throws -> PlanHeatmap {
        try await client.send(Endpoints.planHeatmap(request))
    }

    public func fetchPlans() async throws -> [WorkoutPlanSummary] { try await client.send(Endpoints.listPlans) }
    public func fetchPlan(id: String) async throws -> WorkoutPlan { try await client.send(Endpoints.getPlan(id: id)) }
    public func createPlan(_ request: PlanRequest) async throws -> WorkoutPlan {
        try await client.send(Endpoints.createPlan(request))
    }
    public func updatePlan(id: String, _ request: PlanRequest) async throws -> WorkoutPlan {
        try await client.send(Endpoints.updatePlan(id: id, request))
    }
    public func deletePlan(id: String) async throws { _ = try await client.send(Endpoints.deletePlan(id: id)) }

    public func fetchExercises(muscleGroup: String?, search: String?) async throws -> [ExerciseCatalogItem] {
        try await client.send(Endpoints.listExercises(muscleGroup: muscleGroup, search: search))
    }

    public func fetchWorkouts(limit: Int, nextToken: String?) async throws -> WorkoutListPage {
        try await client.send(Endpoints.listWorkouts(limit: limit, nextToken: nextToken))
    }
    public func fetchWorkout(id: String) async throws -> WorkoutInstance {
        try await client.send(Endpoints.getWorkout(id: id))
    }
    public func createWorkout(_ request: CreateWorkoutRequest) async throws -> WorkoutInstance {
        try await client.send(Endpoints.createWorkout(request))
    }
    public func updateWorkout(id: String, _ request: UpdateWorkoutRequest) async throws -> WorkoutInstance {
        try await client.send(Endpoints.updateWorkout(id: id, request))
    }
}
