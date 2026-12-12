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
/// 2026-12-14T12:00Z (a Monday).
private let monday = Clock { Date(timeIntervalSince1970: 1_797_249_600) }

@Suite("Plan models")
struct PlanModelTests {
    @Test func scheduleCodingMatchesTheBackend() throws {
        let days = try JSONEncoder().encode(PlanSchedule.days([.fri, .mon]))
        #expect(String(decoding: days, as: UTF8.self).contains(#""days":["mon","fri"]"#))
        let freq = try JSONDecoder().decode(PlanSchedule.self, from: Data(#"{"type":"frequency","timesPerWeek":3}"#.utf8))
        #expect(freq == .frequency(timesPerWeek: 3))
        let unknownDay = try JSONDecoder().decode(PlanSchedule.self, from: Data(#"{"type":"days","days":["wed","xyz","mon"]}"#.utf8))
        #expect(unknownDay == .days([.mon, .wed]))
    }

    @Test func scheduleSummary() {
        #expect(PlanSchedule.days([.wed, .mon, .fri]).summary == "Mon · Wed · Fri")
        #expect(PlanSchedule.days(Weekday.allCases).summary == "Every day")
        #expect(PlanSchedule.frequency(timesPerWeek: 2).summary == "2× per week")
    }

    @Test func planExerciseKeepsOnlyTheRelevantTargets() {
        let timed = WorkoutExercise(exerciseId: "plank", exerciseName: "Plank", modality: .duration, sets: 3, reps: 10, durationSeconds: 60, orderIndex: 0)
        let p = PlanExercise(timed, orderIndex: 2)
        #expect(p.sets == nil && p.reps == nil && p.durationSeconds == 60 && p.orderIndex == 2)
    }

    @Test func planHeatmapDecodesWeeklySets() throws {
        let json = #"{"days":30,"weeklyTarget":10,"sessionCount":12.9,"muscles":[{"muscle":"lats","score":90,"weeklySets":9}],"unmappedExerciseIds":[]}"#
        let h = try JSONDecoder().decode(PlanHeatmap.self, from: Data(json.utf8))
        #expect(h.sessionCount == 12.9)
        #expect(h.scoresByMuscle[.lats]?.sets == 9)
    }

    @Test func arrayOffsetHelpersMatchSwiftUISemantics() {
        var a = ["a", "b", "c", "d"]
        a.moveOffsets([0], to: 3)
        #expect(a == ["b", "c", "a", "d"])
        a.moveOffsets([3], to: 0)
        #expect(a == ["d", "b", "c", "a"])
        a.removeOffsets([0, 2])
        #expect(a == ["b", "a"])
    }
}

@Suite("Plan workout editor")
@MainActor
struct PlanWorkoutEditorTests {
    let api = FakeAPI()

    @Test func validatesNameDaysAndExercises() {
        let editor = PlanWorkoutEditorModel(draft: nil, api: api)
        #expect(editor.isNew)
        #expect(editor.validationMessage == "Name this workout")
        editor.name = "  Push  "
        #expect(editor.validationMessage == "Pick at least one day")
        editor.toggleDay(.wed); editor.toggleDay(.mon)
        #expect(editor.validationMessage == "Add at least one exercise")
        editor.toggle(bench)
        #expect(editor.canSave)
        #expect(editor.draft.name == "Push")
        #expect(editor.draft.schedule == .days([.mon, .wed]))
        editor.scheduleKind = .frequency
        editor.timesPerWeek = 9
        #expect(editor.schedule == .frequency(timesPerWeek: 7))
    }

    @Test func togglingAndReordering() {
        let editor = PlanWorkoutEditorModel(draft: nil, api: api)
        editor.toggle(bench); editor.toggle(row)
        editor.move(from: [1], to: 0)
        #expect(editor.exercises.map(\.exerciseId) == ["row", "bench"])
        #expect(editor.exercises.map(\.orderIndex) == [0, 1])
        editor.toggle(row)
        #expect(editor.exercises.map(\.exerciseId) == ["bench"])
        #expect(editor.exercises[0].orderIndex == 0)
    }

    @Test func editingKeepsTheDraftIdentity() {
        let draft = PlanWorkoutDraft(name: "Run", schedule: .frequency(timesPerWeek: 2), exercises: [])
        let editor = PlanWorkoutEditorModel(draft: draft, api: api)
        #expect(!editor.isNew)
        #expect(editor.scheduleKind == .frequency && editor.timesPerWeek == 2)
        #expect(editor.draft.id == draft.id)
    }

    @Test func pastWorkoutPrefillsExercisesAndName() {
        let editor = PlanWorkoutEditorModel(draft: nil, api: api)
        var skipped = WorkoutExercise(catalogItem: row, orderIndex: 1)
        skipped.skipped = true
        var done = WorkoutExercise(catalogItem: bench, orderIndex: 0)
        done.weight = 185
        let past = WorkoutInstance(workoutInstanceId: "w1", status: .completed, startedAt: Date(), exercises: [done, skipped])
        editor.loadPastWorkout(past)
        #expect(editor.exercises.map(\.exerciseId) == ["bench"])
        #expect(editor.exercises[0].weight == nil)
        #expect(editor.name == "Bench, Barbell")
    }
}

@Suite("Plan builder")
@MainActor
struct PlanBuilderTests {
    let api = FakeAPI()

    func makeBuilder(editing plan: WorkoutPlan? = nil) -> PlanBuilderModel {
        PlanBuilderModel(api: api, editing: plan, clock: monday, calendar: utc) {}
    }

    func pushDraft() -> PlanWorkoutDraft {
        PlanWorkoutDraft(name: "Push", schedule: .days([.mon, .wed, .fri]), exercises: [WorkoutExercise(catalogItem: bench, orderIndex: 0)])
    }

    @Test func defaultsToFourWeeksFromToday() {
        let b = makeBuilder()
        #expect(b.startKey == "2026-12-14")
        #expect(b.endKey == "2027-01-10")
        #expect(b.validationMessage == "Give your plan a name")
        b.name = "Winter"
        #expect(b.validationMessage == "Add at least one workout")
        b.upsert(pushDraft())
        #expect(b.canSave)
    }

    @Test func endDateFollowsAnEarlierStartAndTheSpanIsCapped() {
        let b = makeBuilder()
        b.name = "x"; b.upsert(pushDraft())
        b.startDate = utc.date(byAdding: .day, value: 60, to: b.startDate)!
        #expect(b.endKey == b.startKey)
        b.endDate = utc.date(byAdding: .day, value: 366, to: b.startDate)!
        #expect(b.validationMessage == "A plan can be at most one year long")
        b.endDate = b.maxEndDate
        #expect(b.canSave)
    }

    @Test func upsertReplacesByIdAndAppendsNew() {
        let b = makeBuilder()
        var push = pushDraft()
        b.upsert(push)
        push.name = "Push A"
        b.upsert(push)
        b.upsert(PlanWorkoutDraft(name: "Pull", schedule: .days([.tue]), exercises: []))
        #expect(b.workouts.map(\.name) == ["Push A", "Pull"])
        b.moveWorkouts(from: [1], to: 0)
        #expect(b.workouts.map(\.name) == ["Pull", "Push A"])
        b.removeWorkouts(at: [0])
        #expect(b.workouts.map(\.name) == ["Push A"])
    }

    @Test func heatmapRequestCarriesDatesAndSchedules() {
        let b = makeBuilder()
        b.upsert(pushDraft())
        let request = b.heatmapRequest
        #expect(request.startDate == "2026-12-14" && request.endDate == "2027-01-10")
        #expect(request.workouts.first?.schedule == .days([.mon, .wed, .fri]))
        #expect(request.workouts.first?.exercises.first?.exerciseId == "bench")
    }

    @Test func createsThenEditsThePlan() async throws {
        let b = makeBuilder()
        b.name = "  Winter  "
        b.upsert(pushDraft())
        let created = try #require(await b.save())
        #expect(created.name == "Winter")
        let sent = try #require(api.planRequests.get().first)
        #expect(sent.workouts[0].exercises[0] == PlanExercise(exerciseId: "bench", exerciseName: "Bench Press", modality: .setsReps, sets: 4, reps: 6, orderIndex: 0))

        let editor = makeBuilder(editing: created)
        #expect(editor.isEditing && editor.name == "Winter" && editor.workouts.count == 1)
        editor.name = "Winter v2"
        let updated = try #require(await editor.save())
        #expect(updated.planId == created.planId && updated.name == "Winter v2")
        #expect(api.calls.get().contains("updatePlan:\(created.planId)"))
    }

    @Test func saveFailureKeepsTheDraft() async {
        api.fail(.createPlan, with: APIError.server(status: 500))
        let b = makeBuilder()
        b.name = "x"; b.upsert(pushDraft())
        #expect(await b.save() == nil)
        #expect(b.saveError != nil)
        #expect(b.workouts.count == 1)
    }
}

@Suite("Plan heatmap model")
@MainActor
struct PlanHeatmapModelTests {
    let api = FakeAPI()

    func request(_ exercises: [PlanExercise]) -> PlanHeatmapRequest {
        PlanHeatmapRequest(startDate: "2026-12-14", endDate: "2027-01-10", workouts: [(.days([.mon]), exercises)])
    }

    @Test func emptyPlanClearsWithoutARequest() async {
        let model = PlanHeatmapModel(api: api) { _ in }
        await model.refresh(for: request([]))
        #expect(model.heatmap == .empty)
        #expect(api.planHeatmapRequests.get().isEmpty)
    }

    @Test func fetchesOnceForTheSameRequest() async {
        let model = PlanHeatmapModel(api: api) { _ in }
        let r = request([PlanExercise(exerciseId: "bench", exerciseName: "Bench", modality: .setsReps, sets: 3, reps: 8)])
        await model.refresh(for: r)
        await model.refresh(for: r)
        #expect(api.planHeatmapRequests.get().count == 1)
        #expect(model.heatmap.scoresByMuscle[.lats]?.score == 60)
    }

    @Test func errorKeepsThePreviousResultAndRetries() async {
        let model = PlanHeatmapModel(api: api) { _ in }
        let r = request([PlanExercise(exerciseId: "bench", exerciseName: "Bench", modality: .setsReps, sets: 3, reps: 8)])
        await model.refresh(for: r)
        api.fail(.planHeatmap, with: APIError.server(status: 500))
        let r2 = request([PlanExercise(exerciseId: "row", exerciseName: "Row", modality: .setsReps, sets: 3, reps: 8)])
        await model.refresh(for: r2)
        #expect(model.errorMessage != nil)
        #expect(model.heatmap.scoresByMuscle[.lats] != nil)
        api.succeed(.planHeatmap)
        await model.refresh(for: r2)
        #expect(model.errorMessage == nil)
    }
}

@Suite("Plans list and detail")
@MainActor
struct PlansListTests {
    let api = FakeAPI()

    func seed(_ id: String, start: String) -> WorkoutPlan {
        let plan = WorkoutPlan(planId: id, name: id, startDate: start, endDate: start, workouts: [
            PlanWorkout(planWorkoutId: "\(id)-w", orderIndex: 0, name: "Push", schedule: .days([.mon]), exercises: []),
        ])
        api.plans.mutate { $0[id] = plan }
        return plan
    }

    @Test func listsNewestFirstAndDeletesOptimistically() async {
        _ = seed("a", start: "2026-01-01"); _ = seed("b", start: "2026-06-01")
        let list = PlansListModel(api: api) {}
        await list.load()
        #expect(list.state == .loaded)
        #expect(list.plans.map(\.planId) == ["b", "a"])
        await list.delete("b")
        #expect(list.plans.map(\.planId) == ["a"])
        #expect(api.plans.get()["b"] == nil)
    }

    @Test func failedDeleteRestoresThePlan() async {
        _ = seed("a", start: "2026-01-01"); _ = seed("b", start: "2026-06-01")
        let list = PlansListModel(api: api) {}
        await list.load()
        api.fail(.deletePlan, with: APIError.server(status: 500))
        await list.delete("a")
        #expect(list.plans.map(\.planId) == ["b", "a"])
        #expect(list.deleteError != nil)
    }

    @Test func didSaveInsertsOrReplaces() async {
        let list = PlansListModel(api: api) {}
        await list.load()
        let plan = WorkoutPlan(planId: "n", name: "New", startDate: "2026-12-14", endDate: "2027-01-10", workouts: [])
        list.didSave(plan)
        var renamed = plan; renamed.name = "Renamed"
        list.didSave(renamed)
        #expect(list.plans.map(\.name) == ["Renamed"])
    }

    @Test func detailLoadsAndDeletes() async {
        _ = seed("a", start: "2026-12-14")
        let detail = PlanDetailModel(planId: "a", api: api) {}
        await detail.load()
        #expect(detail.state == .loaded)
        #expect(detail.heatmapRequest?.workouts.count == 1)
        #expect(await detail.delete())
        #expect(detail.state == .deleted)
    }

    @Test func missingPlanShowsDeleted() async {
        let detail = PlanDetailModel(planId: "gone", api: api) {}
        await detail.load()
        #expect(detail.state == .deleted)
    }
}

@Suite("Plan dates")
struct PlanDatesTests {
    @Test func keysRoundTripInTheGivenCalendar() {
        let d = PlanDates.date("2027-03-01", calendar: utc)!
        #expect(PlanDates.key(d, calendar: utc) == "2027-03-01")
        #expect(PlanDates.days(from: PlanDates.date("2026-12-14", calendar: utc)!, to: d, calendar: utc) == 77)
        #expect(PlanDates.rangeText(start: "2026-12-14", end: "2027-01-10", calendar: utc).contains("2027"))
    }
}
