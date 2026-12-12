import RookFeatures
import RookModels
import SwiftUI

/// Presents the plan builder for a new plan, or to edit `plan`.
struct PlanEditorTarget: Identifiable {
    let id = UUID()
    let plan: WorkoutPlan?
}

/// The plan builder in its own navigation stack (presented from Profile and plan detail).
struct PlanBuilderSheet: View {
    let factory: PlanFactory
    let plan: WorkoutPlan?
    let onSaved: (WorkoutPlan) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlanBuilderView(model: factory.builder(editing: plan), makeHistory: factory.history, unit: factory.unit) { saved in
                onSaved(saved)
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}

// MARK: - Profile card

/// Profile's "Workout Plans" card: the newest few plans, New Plan, and See All.
struct PlansCard: View {
    let model: PlansListModel
    let factory: PlanFactory
    @State private var creating: PlanEditorTarget?
    private let shown = 3

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                Label("Workout Plans", systemImage: "calendar")
                    .font(.headline)
                    .labelStyle(TintedIconLabelStyle(tint: Theme.primaryLight))
                Spacer()
                Button {
                    creating = PlanEditorTarget(plan: nil)
                } label: {
                    Label("New Plan", systemImage: "plus").font(.subheadline.weight(.semibold))
                }
                .tint(Theme.primaryLight)
                .accessibilityIdentifier("plans.new")
            }

            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, Theme.Spacing.m)
            case .failed(let message):
                ErrorStateView(message: message) { Task { await model.load() } }
            case .loaded:
                if model.plans.isEmpty {
                    Text("Map out the workouts you want to do over the coming weeks and see which muscles the plan covers.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.plans.prefix(shown)) { plan in
                        NavigationLink(value: AppRoute.planDetail(plan.planId)) { PlanSummaryRow(plan: plan) }
                            .buttonStyle(.plain)
                        if plan.planId != model.plans.prefix(shown).last?.planId { Divider() }
                    }
                    if model.plans.count > shown {
                        NavigationLink(value: AppRoute.plans) {
                            Text("See all \(model.plans.count) plans")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.primaryLight)
                        }
                        .padding(.top, Theme.Spacing.xs)
                    }
                }
            }
        }
        .rookCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.plans")
        .task { await model.load() }
        .sheet(item: $creating) { target in
            PlanBuilderSheet(factory: factory, plan: target.plan) { model.didSave($0) }
        }
    }
}

struct PlanSummaryRow: View {
    let plan: WorkoutPlanSummary
    /// Off inside a List, whose NavigationLink already draws a disclosure chevron.
    var showsChevron = true

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.name).font(.subheadline.weight(.semibold))
                Text("\(PlanDates.rangeText(start: plan.startDate, end: plan.endDate)) · \(plan.workoutCount) workout\(plan.workoutCount == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if showsChevron {
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - All plans

struct PlansListView: View {
    let model: PlansListModel
    let factory: PlanFactory
    @State private var creating: PlanEditorTarget?

    var body: some View {
        List {
            if let error = model.deleteError {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.danger)
                    .listRowBackground(Color.clear)
            }
            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            case .failed(let message):
                ErrorStateView(message: message) { Task { await model.load() } }.listRowBackground(Color.clear)
            case .loaded:
                if model.plans.isEmpty {
                    EmptyStateView(
                        systemImage: "calendar", title: "No plans yet",
                        message: "Plan the workouts you want to do over the coming weeks.",
                        actionTitle: "New Plan"
                    ) { creating = PlanEditorTarget(plan: nil) }
                    .listRowBackground(Color.clear)
                }
                ForEach(model.plans) { plan in
                    NavigationLink(value: AppRoute.planDetail(plan.planId)) { PlanSummaryRow(plan: plan, showsChevron: false) }
                        .swipeActions {
                            Button("Delete", role: .destructive) { Task { await model.delete(plan.planId) } }
                        }
                        .rookRow()
                }
            }
        }
        .listStyle(.insetGrouped)
        .rookListStyle()
        .navigationTitle("Workout Plans")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = PlanEditorTarget(plan: nil) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New Plan")
            }
        }
        .refreshable { await model.load() }
        .task { await model.load() }
        .sheet(item: $creating) { target in
            PlanBuilderSheet(factory: factory, plan: target.plan) { model.didSave($0) }
        }
    }
}

// MARK: - Detail

struct PlanDetailView: View {
    @State private var model: PlanDetailModel
    let list: PlansListModel
    let factory: PlanFactory
    @State private var editing: PlanEditorTarget?
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    init(model: PlanDetailModel, list: PlansListModel, factory: PlanFactory) {
        _model = State(initialValue: model)
        self.list = list
        self.factory = factory
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ErrorStateView(message: message) { Task { await model.load() } }
                    .frame(maxHeight: .infinity)
            case .deleted:
                EmptyStateView(systemImage: "calendar.badge.minus", title: "Plan deleted")
                    .frame(maxHeight: .infinity)
            case .loaded:
                if let plan = model.plan { content(plan) }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(model.plan?.name ?? "Plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let plan = model.plan, model.state == .loaded {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edit", systemImage: "pencil") { editing = PlanEditorTarget(plan: plan) }
                        Button("Delete", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Plan actions")
                    .accessibilityIdentifier("plan.actions")
                }
            }
        }
        .confirmationDialog("Delete this plan?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete plan", role: .destructive) {
                Task {
                    if await model.delete() {
                        list.didDelete(model.planId)
                        dismiss()
                    }
                }
            }
        } message: {
            Text("Your workout history isn't affected.")
        }
        .task { await model.load() }
        .task(id: model.heatmapRequest) {
            if let request = model.heatmapRequest { await model.heatmap.refresh(for: request, debounce: false) }
        }
        .sheet(item: $editing) { target in
            PlanBuilderSheet(factory: factory, plan: target.plan) { saved in
                model.didSave(saved)
                list.didSave(saved)
            }
        }
    }

    private func content(_ plan: WorkoutPlan) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.name).font(.title2.bold())
                    Text(PlanDates.rangeText(start: plan.startDate, end: plan.endDate))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                if let error = model.deleteError {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Text("First 30 days").font(.headline)
                    PlanHeatmapSection(heatmap: model.heatmap)
                }
                .rookCard()

                Text("Workouts").font(.headline).padding(.top, Theme.Spacing.xs)
                ForEach(plan.workouts.sorted { $0.orderIndex < $1.orderIndex }) { workout in
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(workout.name).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(workout.schedule.summary)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.primaryLight)
                        }
                        ForEach(workout.exercises.sorted { $0.orderIndex < $1.orderIndex }, id: \.orderIndex) { exercise in
                            HStack {
                                Text(exercise.exerciseName).font(.subheadline)
                                Spacer()
                                Text(target(exercise))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .rookCard()
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(Theme.Spacing.m)
        }
    }

    private func target(_ e: PlanExercise) -> String {
        if e.modality.isTimed {
            let seconds = e.durationSeconds ?? 0
            return seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds) s"
        }
        return "\(e.sets ?? 0) × \(e.reps ?? 0)"
    }
}
