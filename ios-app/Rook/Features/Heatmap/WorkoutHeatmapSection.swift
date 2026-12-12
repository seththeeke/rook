import RookFeatures
import SwiftUI

/// A single workout's heatmap (Review Workout, workout detail): keeps the last result on screen while a
/// newer one loads.
struct WorkoutHeatmapSection: View {
    let heatmap: WorkoutHeatmapModel

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            MuscleHeatmapView(
                scores: heatmap.heatmap.scoresByMuscle,
                context: .workout(sessionTarget: heatmap.heatmap.sessionTarget),
                figureHeight: 210
            )
            .opacity(heatmap.isLoading ? 0.7 : 1)
            .animation(.easeInOut(duration: 0.2), value: heatmap.isLoading)
            if let error = heatmap.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}
