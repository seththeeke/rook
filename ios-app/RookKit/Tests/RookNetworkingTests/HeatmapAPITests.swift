import Foundation
import Testing
import RookModels
@testable import RookNetworking

@Suite("Heatmap API")
struct HeatmapAPITests {
    private func api(_ server: StubServer) -> LiveRookAPI {
        LiveRookAPI(client: server.client(retry: .none))
    }

    @Test func dashboardHeatmapDecodesAllRanges() async throws {
        let server = StubServer()
        let log = RequestLog()
        server.respond { request in
            log.append(request)
            return .json(200, """
            {"generatedAt":"2026-12-12T15:04:05.000Z","weeklyTarget":10,"ranges":{
              "30":{"days":30,"workoutCount":9,"muscles":[{"muscle":"middle_chest","score":100,"weeklySets":11.2},{"muscle":"brand_new","score":5,"weeklySets":0.3}]},
              "60":{"days":60,"workoutCount":17,"muscles":[]},
              "90":{"days":90,"workoutCount":24,"muscles":[]}}}
            """)
        }
        let heatmap = try await api(server).fetchDashboardHeatmap()
        #expect(log.requests.map { "\($0.httpMethod!) \($0.url!.path())" } == ["GET /heatmap/me"])
        #expect(heatmap.weeklyTarget == 10)
        let thirty = heatmap.range(days: 30)
        #expect(thirty.workoutCount == 9)
        #expect(thirty.muscles.first == MuscleScore(muscle: .middleChest, score: 100, sets: 11.2))
        #expect(thirty.muscles.last?.muscle.rawValue == "brand_new")
        #expect(heatmap.range(days: 90).workoutCount == 24)
        // A range the server didn't send reads as empty rather than failing.
        #expect(heatmap.range(days: 7) == HeatmapRange(days: 7))
    }

    @Test func workoutHeatmapPostsOnlyCalculationFields() async throws {
        let server = StubServer()
        let log = RequestLog()
        server.respond { request in
            log.append(request)
            return .json(200, #"{"sessionTarget":6,"muscles":[{"muscle":"quads","score":50,"weightedSets":3}],"unmappedExerciseIds":["x"]}"#)
        }
        let exercises = [
            WorkoutExercise(exerciseId: "squat", exerciseName: "Squat", modality: .setsReps, sets: 3, reps: 8, weight: 225, notes: "deep", orderIndex: 0),
            WorkoutExercise(exerciseId: "plank", exerciseName: "Plank", modality: .duration, durationSeconds: 60, skipped: true, orderIndex: 1),
        ]
        let heatmap = try await api(server).fetchWorkoutHeatmap(exercises)
        #expect(heatmap.muscles == [MuscleScore(muscle: .quads, score: 50, sets: 3)])
        #expect(heatmap.unmappedExerciseIds == ["x"])
        #expect(heatmap.sessionTarget == 6)

        let request = try #require(log.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/heatmap/workout")
        let body = try #require(JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
        let sent = try #require(body["exercises"] as? [[String: Any]])
        #expect(sent.count == 2)
        #expect(Set(sent[0].keys) == ["exerciseId", "modality", "sets", "reps", "skipped"])
        #expect(sent[0]["exerciseId"] as? String == "squat")
        #expect(sent[1]["durationSeconds"] as? Int == 60)
        #expect(sent[1]["skipped"] as? Bool == true)
    }
}
