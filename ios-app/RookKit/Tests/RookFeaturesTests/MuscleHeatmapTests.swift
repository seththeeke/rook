import Foundation
import Testing
import RookModels
import RookNetworking
@testable import RookFeatures

@Suite("Heatmap color")
struct HeatmapColorTests {
    @Test func stopsAreGreenYellowRed() {
        #expect(HeatmapColor.rgb(score: 1) == HeatmapColor.low)
        #expect(HeatmapColor.rgb(score: 50) == HeatmapColor.mid)
        #expect(HeatmapColor.rgb(score: 100) == HeatmapColor.high)
    }

    @Test func clampsOutOfRangeScores() {
        #expect(HeatmapColor.rgb(score: 0) == HeatmapColor.low)
        #expect(HeatmapColor.rgb(score: -5) == HeatmapColor.low)
        #expect(HeatmapColor.rgb(score: 250) == HeatmapColor.high)
    }

    @Test func interpolatesBetweenStops() {
        let c = HeatmapColor.rgb(score: 75)
        let expected = HeatmapColor.mix(HeatmapColor.mid, HeatmapColor.high, 0.5)
        #expect(abs(c.red - expected.red) < 1e-9)
        #expect(abs(c.green - expected.green) < 1e-9)
        // Red channel rises and green falls as the score climbs past yellow.
        #expect(HeatmapColor.rgb(score: 90).green < HeatmapColor.rgb(score: 60).green)
    }
}

@Suite("Heatmap period")
struct HeatmapPeriodTests {
    @Test func titlesAndDays() {
        #expect(HeatmapPeriod.allCases.map(\.days) == [30, 60, 90])
        #expect(HeatmapPeriod.days60.title == "60d")
        #expect(HeatmapPeriod.days90.phrase == "the last 90 days")
    }
}

@Suite("Workout heatmap model")
@MainActor
struct WorkoutHeatmapModelTests {
    let api = FakeAPI()
    let sleeps = Locked<[Duration]>([])

    func makeModel(sleep: Sleeper? = nil) -> WorkoutHeatmapModel {
        let sleeps = sleeps
        return WorkoutHeatmapModel(api: api, sleep: sleep ?? { duration in sleeps.mutate { $0.append(duration) } })
    }

    let squat = WorkoutExercise(exerciseId: "squat", exerciseName: "Squat", modality: .setsReps, sets: 3, reps: 8, orderIndex: 0)
    let bench = WorkoutExercise(exerciseId: "bench", exerciseName: "Bench", modality: .setsReps, sets: 3, reps: 8, orderIndex: 1)

    @Test func debouncesThenFetches() async {
        let model = makeModel()
        await model.refresh(for: [squat])
        #expect(sleeps.get() == [WorkoutHeatmapModel.debounce])
        #expect(api.count(.workoutHeatmap) == 1)
        #expect(model.heatmap.muscles == [MuscleScore(muscle: .quads, score: 50, sets: 3)])
        #expect(!model.isLoading)
        #expect(model.errorMessage == nil)
    }

    @Test func completedWorkoutSkipsTheDebounce() async {
        let model = makeModel()
        await model.refresh(for: [squat, bench], debounce: false)
        #expect(sleeps.get().isEmpty)
        #expect(api.count(.workoutHeatmap) == 1)
        #expect(model.heatmap.muscles.first?.score == 100)
    }

    @Test func unchangedInputsDoNotRefetch() async {
        let model = makeModel()
        await model.refresh(for: [squat])
        // Name/weight/notes don't affect the calculation; only the calculation fields do.
        var renamed = squat
        renamed.exerciseName = "Back Squat"
        renamed.weight = 225
        await model.refresh(for: [renamed])
        #expect(api.count(.workoutHeatmap) == 1)

        var moreSets = squat
        moreSets.sets = 5
        await model.refresh(for: [moreSets])
        #expect(api.count(.workoutHeatmap) == 2)
        #expect(api.workoutHeatmapRequests.get().last?.first?.sets == 5)
    }

    @Test func emptyDraftClearsWithoutARequest() async {
        let model = makeModel()
        await model.refresh(for: [squat, bench])
        #expect(!model.heatmap.muscles.isEmpty)
        await model.refresh(for: [])
        #expect(model.heatmap == .empty)
        #expect(api.count(.workoutHeatmap) == 1)
    }

    @Test func cancelledDuringDebounceSendsNothing() async {
        let model = makeModel(sleep: { _ in throw CancellationError() })
        await model.refresh(for: [squat])
        #expect(api.count(.workoutHeatmap) == 0)
        #expect(model.heatmap == .empty)
    }

    @Test func errorKeepsPreviousResultAndRetrySameInputs() async {
        let model = makeModel()
        await model.refresh(for: [squat])
        let previous = model.heatmap

        api.fail(.workoutHeatmap, with: APIError.server(status: 500))
        await model.refresh(for: [squat, bench])
        #expect(model.errorMessage != nil)
        #expect(model.heatmap == previous)

        api.succeed(.workoutHeatmap)
        // Same inputs as the failed attempt are retried rather than deduped.
        await model.refresh(for: [squat, bench])
        #expect(model.errorMessage == nil)
        #expect(model.heatmap.muscles.first?.score == 100)
        #expect(api.count(.workoutHeatmap) == 3)
    }
}

@Suite("Dashboard heatmap")
@MainActor
struct DashboardHeatmapTests {
    let api = FakeAPI()

    func makeModel() -> DashboardModel {
        DashboardModel(api: api, unit: .lbs, clock: Clock { dashNow }, calendar: nyCalendar) {}
    }

    @Test func loadsWithTheDashboard() async {
        api.dashboardHeatmap = DashboardHeatmap(weeklyTarget: 10, ranges: [
            "30": HeatmapRange(days: 30, workoutCount: 4, muscles: [MuscleScore(muscle: .lats, score: 80, sets: 8)]),
        ])
        let model = makeModel()
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.heatmap?.range(days: 30).workoutCount == 4)
        #expect(model.heatmapError == nil)
        #expect(api.count(.dashboardHeatmap) == 1)
    }

    @Test func heatmapFailureDoesNotFailTheDashboard() async {
        api.fail(.dashboardHeatmap, with: APIError.server(status: 500))
        let model = makeModel()
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.heatmap == nil)
        #expect(model.heatmapError != nil)

        api.succeed(.dashboardHeatmap)
        await model.loadHeatmap()
        #expect(model.heatmapError == nil)
        #expect(model.heatmap != nil)
    }

    @Test func refreshFailureKeepsEarlierHeatmap() async {
        let model = makeModel()
        await model.load()
        #expect(model.heatmap != nil)
        api.fail(.dashboardHeatmap, with: APIError.server(status: 503))
        await model.load()
        #expect(model.heatmap != nil)
        #expect(model.heatmapError != nil)
    }
}
