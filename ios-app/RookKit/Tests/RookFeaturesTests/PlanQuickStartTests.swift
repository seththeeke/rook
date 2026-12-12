import Foundation
import Testing
import RookModels
import RookNetworking
@testable import RookFeatures

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
/// 2026-12-16T12:00Z, a Wednesday.
private let wednesday = Date(timeIntervalSince1970: 1_797_422_400)

private func ex(_ id: String, _ i: Int) -> PlanExercise {
    PlanExercise(exerciseId: id, exerciseName: id.capitalized, modality: .setsReps, sets: 3, reps: 8, orderIndex: i)
}

private let plan = WorkoutPlan(planId: "p1", name: "Winter", startDate: "2026-12-14", endDate: "2027-01-10", workouts: [
    PlanWorkout(planWorkoutId: "w0", orderIndex: 0, name: "Legs", schedule: .days([.mon, .thu]), exercises: [ex("squat", 0)]),
    PlanWorkout(planWorkoutId: "w1", orderIndex: 1, name: "Run", schedule: .frequency(timesPerWeek: 2), exercises: [ex("run", 0)]),
    PlanWorkout(planWorkoutId: "w2", orderIndex: 2, name: "Push", schedule: .days([.mon, .wed, .fri]), exercises: [ex("press", 1), ex("bench", 0)]),
])

@Suite("Active plan")
struct ActivePlanTests {
    @Test func activeIsInclusiveOfBothEnds() {
        let plans = [plan.summary, WorkoutPlanSummary(planId: "p2", name: "Spring", startDate: "2027-03-01", endDate: "2027-03-31", workoutCount: 1)]
        #expect(PlanDates.activePlan(in: plans, on: wednesday, calendar: utc)?.planId == "p1")
        #expect(PlanDates.isActive(start: "2026-12-16", end: "2026-12-16", on: wednesday, calendar: utc))
        #expect(PlanDates.activePlan(in: [plans[1]], on: wednesday, calendar: utc) == nil)
        #expect(PlanDates.weekday(of: wednesday, calendar: utc) == .wed)
    }

    @Test @MainActor func listModelExposesTheActivePlan() async {
        let api = FakeAPI()
        api.plans.mutate { $0["p1"] = plan }
        let list = PlansListModel(api: api, clock: Clock { wednesday }, calendar: utc) {}
        await list.load()
        #expect(list.activePlan?.planId == "p1")
        list.didDelete("p1")
        #expect(list.activePlan == nil)
    }
}

@Suite("Plan quick start")
@MainActor
struct PlanQuickStartTests {
    let api = FakeAPI()

    @Test func todaysWorkoutsComeFirstThenPlanOrder() {
        let items = PlanQuickStart.items(for: plan, on: wednesday, calendar: utc)
        #expect(items.map(\.name) == ["Push", "Legs", "Run"])
        #expect(items.map(\.isScheduledToday) == [true, false, false])
        #expect(items[0].workout.orderedExercises.map(\.exerciseId) == ["bench", "press"])
        #expect(items[0].id == "plan-w2")
    }

    @Test func builderLoadsTheActivePlanAndStartsItsWorkout() async throws {
        api.plans.mutate { $0["p1"] = plan }
        let model = BuilderModel(api: api, aiStream: FakeAIStream(), unit: .lbs, aiAllowed: true, search: ExerciseSearchModel(api: api)) {}
        await model.loadPlanQuickStarts(now: wednesday, calendar: utc)
        #expect(model.planQuickStarts.map(\.name) == ["Push", "Legs", "Run"])
        _ = await model.quickStart(model.planQuickStarts[0].workout)
        let request = try #require(api.createdWorkouts.get().first)
        #expect(request.exercises.map(\.exerciseId) == ["bench", "press"])
        #expect(request.exercises.allSatisfy { $0.sets == 3 && $0.reps == 8 })
    }

    @Test func noActivePlanMeansNoItems() async {
        api.plans.mutate { $0["p2"] = WorkoutPlan(planId: "p2", name: "Later", startDate: "2027-03-01", endDate: "2027-03-31", workouts: plan.workouts) }
        let model = BuilderModel(api: api, aiStream: FakeAIStream(), unit: .lbs, aiAllowed: true, search: ExerciseSearchModel(api: api)) {}
        await model.loadPlanQuickStarts(now: wednesday, calendar: utc)
        #expect(model.planQuickStarts.isEmpty)
        #expect(!api.calls.get().contains { $0.hasPrefix("plan:") })
    }
}

@Suite("All exercises")
@MainActor
struct AllExercisesTests {
    let api = FakeAPI()

    func entry(_ id: String, _ name: String) -> AllExercisesModel.Row {
        .init(id: id, exerciseName: name, lastPerformed: nil, metric: .reps, latest: 10, delta: nil)
    }

    @Test func filtersByTextAndMuscleGroup() async {
        api.exercises = [bench, row, plank]
        let model = AllExercisesModel(exercises: [entry("bench", "Bench Press"), entry("row", "Barbell Row"), entry("curl", "Cable Curl")], api: api)
        #expect(model.filtered.count == 3)
        await model.loadMuscleGroups()
        // Only groups the user has trained (core/plank isn't in their list).
        #expect(model.availableGroups.map(\.value).sorted() == ["back", "chest"])
        model.query = "bar"
        #expect(model.filtered.map(\.id) == ["row"])
        model.query = ""
        model.muscleGroup = "chest"
        #expect(model.filtered.map(\.id) == ["bench"])
        model.query = "row"
        #expect(model.filtered.isEmpty)
    }

    @Test func catalogFailureKeepsSearchWorking() async {
        api.fail(.exercises, with: APIError.server(status: 500))
        let model = AllExercisesModel(exercises: [entry("bench", "Bench Press")], api: api)
        await model.loadMuscleGroups()
        #expect(model.availableGroups.isEmpty)
        model.query = "bench"
        #expect(model.filtered.count == 1)
    }
}
