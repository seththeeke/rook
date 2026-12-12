import Foundation
import RookModels

public enum HTTPMethod: String, Sendable {
    case get = "GET", post = "POST", patch = "PATCH", put = "PUT", delete = "DELETE"

    /// Methods safe to retry automatically. POST is excluded: retrying a create after an ambiguous
    /// 5xx could create a duplicate workout or gym.
    var isIdempotent: Bool { self != .post }
}

/// Placeholder response type for endpoints that return no body (e.g. 204).
public struct EmptyResponse: Decodable, Equatable, Sendable {
    public init() {}
}

/// A typed description of one API call.
public struct Endpoint<Response: Decodable & Sendable>: Sendable {
    public var method: HTTPMethod
    public var path: String
    public var queryItems: [URLQueryItem]
    public var body: Data?

    public init(method: HTTPMethod, path: String, queryItems: [URLQueryItem] = [], body: Data? = nil) {
        self.method = method
        self.path = path
        self.queryItems = queryItems
        self.body = body
    }

    init<Body: Encodable>(method: HTTPMethod, path: String, json body: Body) {
        // Encoding our own request structs cannot fail; a failure here is a programming error.
        let data = try! RookJSON.makeEncoder().encode(body)
        self.init(method: method, path: path, body: data)
    }
}

/// Every backend route Rook uses (see spec §3.3). Paths mirror the routes declared in the CDK stack (`packages/cdk/lib`).
public enum Endpoints {
    // MARK: Users
    public static let getMe = Endpoint<UserProfile>(method: .get, path: "/users/me")
    public static func updateMe(_ update: UserProfileUpdate) -> Endpoint<UserProfile> {
        .init(method: .patch, path: "/users/me", json: update)
    }
    public static let deleteMe = Endpoint<EmptyResponse>(method: .delete, path: "/users/me")

    // MARK: Gyms
    public static let listGyms = Endpoint<GymsListResponse>(method: .get, path: "/users/me/gyms")
    public static func createGym(_ request: CreateGymRequest) -> Endpoint<Gym> {
        .init(method: .post, path: "/users/me/gyms", json: request)
    }
    public static func updateGym(id: String, _ request: UpdateGymRequest) -> Endpoint<Gym> {
        .init(method: .patch, path: "/users/me/gyms/\(pathEscaped(id))", json: request)
    }
    /// Deleting the default gym also clears the profile's `defaultGymId` on the server.
    public static func deleteGym(id: String) -> Endpoint<EmptyResponse> {
        .init(method: .delete, path: "/users/me/gyms/\(pathEscaped(id))")
    }

    // MARK: Metrics
    public static let globalMetrics = Endpoint<GlobalMetrics>(method: .get, path: "/metrics/me/global")
    public static let exerciseMetrics = Endpoint<[ExerciseMetricsSummary]>(method: .get, path: "/metrics/me/exercises")
    /// One exercise's full session history, oldest first. Range filters are applied on the client.
    public static func exerciseSessions(exerciseId: String) -> Endpoint<ExerciseSessionsResponse> {
        .init(method: .get, path: "/metrics/me/exercises/\(pathEscaped(exerciseId))/sessions")
    }

    // MARK: Muscle heatmap
    /// 30/60/90-day heatmaps of completed workouts, computed on the server per request.
    public static let dashboardHeatmap = Endpoint<DashboardHeatmap>(method: .get, path: "/heatmap/me")
    /// Heatmap of a draft workout (not saved yet). Stateless on the server.
    public static func workoutHeatmap(_ request: WorkoutHeatmapRequest) -> Endpoint<WorkoutHeatmap> {
        .init(method: .post, path: "/heatmap/workout", json: request)
    }

    /// 30-day coverage heatmap of a plan (draft or saved). Stateless on the server.
    public static func planHeatmap(_ request: PlanHeatmapRequest) -> Endpoint<PlanHeatmap> {
        .init(method: .post, path: "/heatmap/plan", json: request)
    }

    // MARK: Workout plans
    public static let listPlans = Endpoint<[WorkoutPlanSummary]>(method: .get, path: "/plans")
    public static func getPlan(id: String) -> Endpoint<WorkoutPlan> {
        .init(method: .get, path: "/plans/\(pathEscaped(id))")
    }
    public static func createPlan(_ request: PlanRequest) -> Endpoint<WorkoutPlan> {
        .init(method: .post, path: "/plans", json: request)
    }
    public static func updatePlan(id: String, _ request: PlanRequest) -> Endpoint<WorkoutPlan> {
        .init(method: .put, path: "/plans/\(pathEscaped(id))", json: request)
    }
    public static func deletePlan(id: String) -> Endpoint<EmptyResponse> {
        .init(method: .delete, path: "/plans/\(pathEscaped(id))")
    }

    // MARK: Exercises
    public static func listExercises(muscleGroup: String? = nil, search: String? = nil) -> Endpoint<[ExerciseCatalogItem]> {
        var query: [URLQueryItem] = []
        if let muscleGroup, !muscleGroup.isEmpty { query.append(.init(name: "muscleGroup", value: muscleGroup)) }
        let trimmed = search?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty { query.append(.init(name: "search", value: trimmed)) }
        return .init(method: .get, path: "/exercises", queryItems: query)
    }

    // MARK: Workouts
    /// Lists the user's workouts, newest first. Note: no `status` filter — the server applies it after
    /// the page limit, which yields sparse pages (spec §6.3). Filter client-side instead.
    public static func listWorkouts(limit: Int = 20, nextToken: String? = nil) -> Endpoint<WorkoutListPage> {
        var query = [URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50)))]
        if let nextToken { query.append(.init(name: "nextToken", value: nextToken)) }
        return .init(method: .get, path: "/workout-instances", queryItems: query)
    }
    public static func getWorkout(id: String) -> Endpoint<WorkoutInstance> {
        .init(method: .get, path: "/workout-instances/\(pathEscaped(id))")
    }
    public static func createWorkout(_ request: CreateWorkoutRequest) -> Endpoint<WorkoutInstance> {
        .init(method: .post, path: "/workout-instances", json: request)
    }
    public static func updateWorkout(id: String, _ request: UpdateWorkoutRequest) -> Endpoint<WorkoutInstance> {
        .init(method: .patch, path: "/workout-instances/\(pathEscaped(id))", json: request)
    }

    static func pathEscaped(_ segment: String) -> String {
        segment.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? segment
    }
}
