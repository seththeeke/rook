import RookFeatures
import RookModels
import SwiftUI

/// What a heatmap describes; drives the sets wording and the info sheet.
enum HeatmapContext: Equatable {
    /// One workout (Review Workout): red at `sessionTarget` weighted sets.
    case workout(sessionTarget: Double)
    /// The dashboard's window: red at `weeklyTarget` weighted sets per week on average.
    case period(days: Int, weeklyTarget: Double)
    /// A workout plan's first `days` days, simulated from its schedule (specs/workout-plan.md).
    case plan(days: Int, weeklyTarget: Double)

    func setsPhrase(_ sets: Double) -> String {
        let value = sets.formatted(.number.precision(.fractionLength(0...1)))
        switch self {
        case .workout: return sets == 1 ? "1 set" : "\(value) sets"
        case .period, .plan: return "\(value) sets/week"
        }
    }
}

extension HeatmapColor.RGB {
    var color: Color { Color(red: red, green: green, blue: blue) }
}

/// Front and back body figures side by side, colored by score, with a legend, tap-to-inspect and an
/// "i" button explaining the calculation (specs/muscle-heatmap-spec.md, D7 and D11).
struct MuscleHeatmapView: View {
    let scores: [HeatmapMuscle: MuscleScore]
    let context: HeatmapContext
    var figureHeight: CGFloat = 230

    @State private var selected: HeatmapMuscle?
    @State private var showingInfo = false

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                figure(.front, label: "Front")
                figure(.back, label: "Back")
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Muscle heatmap")
            .accessibilityValue(summary)
            .accessibilityChildren {
                ForEach(HeatmapMuscle.allCases) { muscle in
                    Text(accessibilityText(muscle))
                }
            }

            selectionDetail
            legend
        }
        .sheet(isPresented: $showingInfo) {
            HeatmapInfoSheet(context: context)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: Figure

    private func figure(_ side: BodyFigure.Side, label: String) -> some View {
        VStack(spacing: 4) {
            ZStack {
                MirroredBlob(points: BodyFigure.torso, mirrored: false).fill(Self.bodyColor)
                ForEach(BodyFigure.limbs.indices, id: \.self) { i in
                    MirroredBlob(points: BodyFigure.limbs[i]).fill(Self.bodyColor)
                }
                MirroredBlob(points: BodyFigure.neck, mirrored: false).fill(Self.bodyColor)
                FigureHead().fill(Self.bodyColor)
                ForEach(Array(BodyFigure.regions(side).enumerated()), id: \.offset) { _, region in
                    regionView(region)
                }
            }
            .aspectRatio(BodyFigure.size.width / BodyFigure.size.height, contentMode: .fit)
            .frame(height: figureHeight)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
                .textCase(.uppercase)
        }
        .frame(maxWidth: .infinity)
    }

    private func regionView(_ region: BodyFigure.Region) -> some View {
        let shape = MirroredBlob(points: region.points)
        let isSelected = selected == region.muscle
        return shape
            .fill(fill(for: region.muscle))
            .overlay(shape.stroke(isSelected ? Color.white : Theme.background.opacity(0.55), lineWidth: isSelected ? 1.5 : 0.6))
            .contentShape(shape)
            .onTapGesture {
                withAnimation(.snappy(duration: 0.2)) {
                    selected = selected == region.muscle ? nil : region.muscle
                }
            }
    }

    private func fill(for muscle: HeatmapMuscle) -> Color {
        guard let score = scores[muscle], score.score > 0 else { return Self.untrainedColor }
        return HeatmapColor.rgb(score: score.score).color
    }

    static let bodyColor = Color(hex: 0x24242D)
    static let untrainedColor = Color(hex: 0x3A3A46)

    // MARK: Detail, legend

    @ViewBuilder
    private var selectionDetail: some View {
        if let muscle = selected {
            HStack(spacing: Theme.Spacing.s) {
                Circle().fill(fill(for: muscle)).frame(width: 10, height: 10)
                Text(muscle.displayName).font(.subheadline.weight(.semibold))
                Spacer()
                if let score = scores[muscle] {
                    Text("\(score.score) · \(context.setsPhrase(score.sets))")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text("Not trained").font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, 6)
            .background(Theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
            .transition(.opacity)
            .accessibilityElement(children: .combine)
        } else {
            Text("Tap a muscle for details")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
        }
    }

    private var legend: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text("Low").font(.caption2).foregroundStyle(Theme.textSecondary)
            LinearGradient(
                colors: [HeatmapColor.low.color, HeatmapColor.mid.color, HeatmapColor.high.color],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(height: 6)
            .clipShape(Capsule())
            Text("High").font(.caption2).foregroundStyle(Theme.textSecondary)
            Button {
                showingInfo = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.body)
                    .foregroundStyle(Theme.primaryLight)
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("How this heatmap works")
            .accessibilityIdentifier("heatmap.info")
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: Accessibility

    private var summary: String {
        let trained = scores.values.filter { $0.score > 0 }.sorted { $0.score > $1.score }
        guard !trained.isEmpty else { return "No muscles trained" }
        let top = trained.prefix(3).map { "\($0.muscle.displayName) \($0.score)" }.joined(separator: ", ")
        return "\(trained.count) muscles trained. Highest: \(top)"
    }

    private func accessibilityText(_ muscle: HeatmapMuscle) -> String {
        guard let score = scores[muscle], score.score > 0 else { return "\(muscle.displayName), not trained" }
        return "\(muscle.displayName), score \(score.score), \(context.setsPhrase(score.sets))"
    }
}

/// Plain-language explanation of the score, plus the "not a recommendation" notice (spec, UX copy).
struct HeatmapInfoSheet: View {
    let context: HeatmapContext
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Text("Each exercise works some muscles a lot (main muscles) and others a little (helper muscles). We count your sets for every exercise: a set counts fully toward its main muscles and about one third toward its helper muscles. Very low-rep (under 6) and very high-rep (over 30) sets count a bit less.")
                    switch context {
                    case .workout(let target):
                        section(
                            "This workout",
                            "A muscle turns fully red at \(number(target)) counted sets in the workout."
                        )
                    case .period(_, let target):
                        section(
                            "Last 30 / 60 / 90 days",
                            "We add up the counted sets for each muscle, divide by the number of weeks, and a muscle turns fully red at \(number(target)) counted sets per week on average. Weeks off lower the average."
                        )
                    case .plan(let days, let target):
                        section(
                            "This plan",
                            "We play out the plan's first \(days) days: each workout counts on its scheduled days (or spread evenly for \"times per week\"). Then we average the counted sets per week, and a muscle turns fully red at \(number(target)) counted sets per week."
                        )
                    }
                    Text(isPlan ? "Gray means the plan doesn't train the muscle." : "Gray means the muscle wasn't trained.")
                        .foregroundStyle(Theme.textSecondary)
                    Label {
                        Text("This heatmap is not a recommendation. It only shows your training volume over time compared with a fixed amount. Do what feels comfortable and right for your body.")
                    } icon: {
                        Image(systemName: "heart.text.square")
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(Theme.Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                    .accessibilityIdentifier("heatmap.disclaimer")
                }
                .font(.subheadline)
                .padding(Theme.Spacing.m)
            }
            .navigationTitle("How this heatmap works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(body)
        }
    }

    private var isPlan: Bool {
        if case .plan = context { return true }
        return false
    }

    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }
}
