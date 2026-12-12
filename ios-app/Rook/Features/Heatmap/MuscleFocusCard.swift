import RookFeatures
import RookModels
import SwiftUI

/// The Muscle Focus card's plan button: open the active plan, or create one (FeatureFlags.workoutPlans).
enum PlanShortcut: Equatable {
    case view(planId: String)
    case create

    var title: String {
        switch self {
        case .view: "View Plan"
        case .create: "Create Plan"
        }
    }
}

/// Dashboard "Muscle Focus" card: the 30/60/90-day muscle heatmap (specs/muscle-heatmap-spec.md, D12).
struct MuscleFocusCard: View {
    let model: DashboardModel
    /// nil hides the plan button.
    var planShortcut: PlanShortcut?
    var onPlanShortcut: (PlanShortcut) -> Void = { _ in }
    @AppStorage("dashboard.heatmapPeriod") private var periodDays = HeatmapPeriod.days30.rawValue
    @State private var isRetrying = false

    private var period: HeatmapPeriod { HeatmapPeriod(rawValue: periodDays) ?? .days30 }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                Label("Muscle Focus", systemImage: "figure.strengthtraining.traditional")
                    .font(.headline)
                    .labelStyle(TintedIconLabelStyle(tint: HeatmapColor.high.color))
                Spacer()
                if let planShortcut {
                    Button(planShortcut.title) { onPlanShortcut(planShortcut) }
                        .font(.subheadline.weight(.semibold))
                        .tint(Theme.primaryLight)
                        .accessibilityIdentifier("dashboard.heatmap.plan")
                }
            }
            Picker("Range", selection: $periodDays.animation(.smooth(duration: 0.3))) {
                ForEach(HeatmapPeriod.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("dashboard.heatmap.range")
            content
        }
        .rookCard()
        .accessibilityIdentifier("dashboard.heatmap")
    }

    @ViewBuilder
    private var content: some View {
        if let heatmap = model.heatmap {
            let range = heatmap.range(days: period.days)
            MuscleHeatmapView(
                scores: range.scoresByMuscle,
                context: .period(days: period.days, weeklyTarget: heatmap.weeklyTarget)
            )
            footer(range: range, weeklyTarget: heatmap.weeklyTarget)
        } else if model.heatmapError == nil {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        }
        if let error = model.heatmapError {
            HStack {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.warning)
                Spacer()
                Button {
                    isRetrying = true
                    Task {
                        await model.loadHeatmap()
                        isRetrying = false
                    }
                } label: {
                    if isRetrying { ProgressView().controlSize(.small) } else { Text("Retry") }
                }
                .font(.footnote.weight(.semibold))
                .disabled(isRetrying)
            }
        }
    }

    private func footer(range: HeatmapRange, weeklyTarget: Double) -> some View {
        let target = weeklyTarget.formatted(.number.precision(.fractionLength(0...1)))
        let text = range.workoutCount == 0
            ? "No completed workouts in \(period.phrase)"
            : "\(range.workoutCount) workout\(range.workoutCount == 1 ? "" : "s") · target \(target) sets/week"
        return Text(text)
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}
