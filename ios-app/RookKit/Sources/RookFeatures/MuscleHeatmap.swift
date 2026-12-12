import Foundation
import Observation
import RookModels
import RookNetworking

/// The dashboard heatmap's window. Scores come from the server (specs/muscle-heatmap-spec.md, Algorithm §4).
public enum HeatmapPeriod: Int, CaseIterable, Identifiable, Sendable {
    case days30 = 30, days60 = 60, days90 = 90

    public var id: Int { rawValue }
    public var days: Int { rawValue }
    public var title: String { "\(rawValue)d" }
    public var phrase: String { "the last \(rawValue) days" }
}

/// Score → heat color: green (1) → yellow (50) → red (100), linear in RGB between the stops.
/// Pure so it can be tested without SwiftUI; the view turns the components into a `Color`.
public enum HeatmapColor {
    public struct RGB: Equatable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double
    }

    public static let low = RGB(hex: 0x34D399)
    public static let mid = RGB(hex: 0xFBBF24)
    public static let high = RGB(hex: 0xEF4444)

    /// Color for a score; scores are clamped to 1...100.
    public static func rgb(score: Int) -> RGB {
        let s = Double(min(max(score, 1), 100))
        if s <= 50 { return mix(low, mid, (s - 1) / 49) }
        return mix(mid, high, (s - 50) / 50)
    }

    static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        // a·(1−t) + b·t lands exactly on each stop at t = 0 and t = 1.
        RGB(red: a.red * (1 - t) + b.red * t, green: a.green * (1 - t) + b.green * t, blue: a.blue * (1 - t) + b.blue * t)
    }
}

extension HeatmapColor.RGB {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// The Review Workout heatmap: recalculated on the server whenever the draft's exercises (or their
/// sets/reps/duration) change, debounced so a burst of stepper taps sends one request.
@MainActor
@Observable
public final class WorkoutHeatmapModel {
    /// Last successful result. Kept while a newer request is in flight, so the figure doesn't flicker.
    public private(set) var heatmap: WorkoutHeatmap = .empty
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?

    public static let debounce: Duration = .milliseconds(400)

    private let api: RookAPI
    private let sleep: Sleeper
    private var lastRequest: WorkoutHeatmapRequest?

    public init(api: RookAPI, sleep: @escaping Sleeper = systemSleeper) {
        self.api = api
        self.sleep = sleep
    }

    /// Recalculates for `exercises` after the debounce. Call from `.task(id:)` so a newer change
    /// cancels the pending one; an unchanged draft (same calculation inputs) sends nothing.
    /// Pass `debounce: false` for a workout that can't change (e.g. a completed one).
    public func refresh(for exercises: [WorkoutExercise], debounce: Bool = true) async {
        let request = WorkoutHeatmapRequest(exercises: exercises)
        guard request != lastRequest || errorMessage != nil else { return }
        if exercises.isEmpty {
            heatmap = .empty
            lastRequest = request
            errorMessage = nil
            return
        }
        if debounce {
            do {
                try await sleep(Self.debounce)
            } catch {
                return
            }
        }
        guard !Task.isCancelled else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await api.fetchWorkoutHeatmap(exercises)
            guard !Task.isCancelled else { return }
            heatmap = result
            lastRequest = request
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = userMessage(for: error)
        }
    }
}
