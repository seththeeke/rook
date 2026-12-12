import RookFeatures
import RookModels
import RookNetworking
import SwiftUI

/// Builds the plan screens' models (one per signed-in session).
@MainActor
struct PlanFactory {
    let api: RookAPI
    let unit: WeightUnit
    let onSessionExpired: @MainActor () async -> Void

    func builder(editing plan: WorkoutPlan? = nil) -> PlanBuilderModel {
        PlanBuilderModel(api: api, editing: plan, onSessionExpired: onSessionExpired)
    }

    func detail(_ planId: String) -> PlanDetailModel {
        PlanDetailModel(planId: planId, api: api, onSessionExpired: onSessionExpired)
    }

    func history() -> HistoryModel {
        HistoryModel(api: api, onSessionExpired: onSessionExpired)
    }
}

// MARK: - Plan builder

/// Create or edit a plan: details, workouts and the live first-30-days heatmap (specs/workout-plan.md).
struct PlanBuilderView: View {
    @State private var model: PlanBuilderModel
    let makeHistory: () -> HistoryModel
    let unit: WeightUnit
    let onSaved: (WorkoutPlan) -> Void
    @State private var editing: PlanWorkoutEditorModel?

    init(model: PlanBuilderModel, makeHistory: @escaping () -> HistoryModel, unit: WeightUnit, onSaved: @escaping (WorkoutPlan) -> Void) {
        _model = State(initialValue: model)
        self.makeHistory = makeHistory
        self.unit = unit
        self.onSaved = onSaved
    }

    var body: some View {
        List {
            Section("Details") {
                TextField("Plan name", text: $model.name)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("plan.name")
                DatePicker("Starts", selection: $model.startDate, displayedComponents: .date)
                DatePicker("Ends", selection: $model.endDate, in: model.startDate...model.maxEndDate, displayedComponents: .date)
            }
            .rookRow()

            Section {
                ForEach(model.workouts) { workout in
                    Button { editing = model.makeEditor(for: workout) } label: {
                        PlanWorkoutRow(name: workout.name, schedule: workout.schedule, exerciseCount: workout.exercises.count)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { model.removeWorkouts(at: $0) }
                .onMove { model.moveWorkouts(from: $0, to: $1) }
                .rookRow()
                if model.workouts.count < PlanLimits.maxWorkouts {
                    Button {
                        editing = model.makeEditor(for: nil)
                    } label: {
                        Label("Add workout", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .tint(Theme.primaryLight)
                    .rookRow()
                    .accessibilityIdentifier("plan.addWorkout")
                }
            } header: {
                Text("Workouts")
            } footer: {
                if model.workouts.isEmpty {
                    Text("Add the workouts you want to repeat, like Push, Pull and Legs, and choose which days each one happens. Two workouts on the same day is fine.")
                }
            }

            Section {
                PlanHeatmapSection(heatmap: model.heatmap, isEmpty: model.workouts.isEmpty)
                    .listRowBackground(Theme.surface)
            } header: {
                Text("First 30 days")
            }
        }
        .listStyle(.insetGrouped)
        .rookListStyle()
        .navigationTitle(model.isEditing ? "Edit Plan" : "New Plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !model.workouts.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
        .safeAreaInset(edge: .bottom) { saveBar }
        .task(id: model.heatmapRequest) { await model.heatmap.refresh(for: model.heatmapRequest) }
        .sheet(item: $editing) { editor in
            PlanWorkoutEditorSheet(editor: editor, makeHistory: makeHistory, unit: unit) { model.upsert($0) }
        }
        .interactiveDismissDisabled(model.isSaving)
    }

    private var saveBar: some View {
        VStack(spacing: Theme.Spacing.s) {
            if let error = model.saveError {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.danger)
            } else if let hint = model.validationMessage {
                Text(hint).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
            RookButton(title: model.isEditing ? "Save changes" : "Save plan", isLoading: model.isSaving) {
                Task { if let plan = await model.save() { onSaved(plan) } }
            }
            .buttonStyle(.rookPrimary)
            .disabled(!model.canSave)
            .accessibilityIdentifier("plan.save")
        }
        .padding(Theme.Spacing.m)
        .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
    }
}

extension PlanWorkoutEditorModel: Identifiable {
    public var id: ObjectIdentifier { ObjectIdentifier(self) }
}

/// A plan workout in a list: name, schedule and exercise count.
struct PlanWorkoutRow: View {
    let name: String
    let schedule: PlanSchedule
    let exerciseCount: Int

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: "figure.strengthtraining.traditional")
                .foregroundStyle(Theme.primaryLight)
                .frame(width: 36, height: 36)
                .background(Theme.primary.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.semibold))
                Text("\(schedule.summary) · \(exerciseCount) exercise\(exerciseCount == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The plan's simulated 30-day heatmap with its session count.
struct PlanHeatmapSection: View {
    let heatmap: PlanHeatmapModel
    var isEmpty = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            if isEmpty {
                Text("Add a workout to see which muscles this plan trains.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Text(sessionsText)
                    .font(.subheadline.weight(.semibold))
                    .contentTransition(.numericText())
            }
            MuscleHeatmapView(
                scores: heatmap.heatmap.scoresByMuscle,
                context: .plan(days: heatmap.heatmap.days, weeklyTarget: heatmap.heatmap.weeklyTarget),
                figureHeight: 210
            )
            .opacity(heatmap.isLoading ? 0.7 : 1)
            .animation(.easeInOut(duration: 0.2), value: heatmap.isLoading)
            if let error = heatmap.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.warning)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan.heatmap")
    }

    private var sessionsText: String {
        let h = heatmap.heatmap
        let count = h.sessionCount.formatted(.number.precision(.fractionLength(0...1)))
        return "\(count) session\(h.sessionCount == 1 ? "" : "s") in the first \(h.days) days"
    }
}

// MARK: - Workout editor

private enum EditorRoute: Hashable { case exercises, pastWorkout }

/// One plan workout: name, schedule (days or times per week) and exercises.
struct PlanWorkoutEditorSheet: View {
    @Bindable var editor: PlanWorkoutEditorModel
    let makeHistory: () -> HistoryModel
    let unit: WeightUnit
    let onSave: (PlanWorkoutDraft) -> Void
    @State private var path: [EditorRoute] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("Workout") {
                    TextField("Name, e.g. Push", text: $editor.name)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("planWorkout.name")
                }
                .rookRow()

                Section("Schedule") {
                    Picker("Schedule", selection: $editor.scheduleKind) {
                        ForEach(PlanWorkoutEditorModel.ScheduleKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    if editor.scheduleKind == .days {
                        HStack(spacing: 6) {
                            ForEach(Weekday.allCases) { day in
                                let on = editor.days.contains(day)
                                Button { editor.toggleDay(day) } label: {
                                    Text(day.letter)
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 40)
                                        .foregroundStyle(on ? .white : Theme.textSecondary)
                                        .background(on ? Theme.primary : Theme.surfaceElevated, in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(day.fullName)
                                .accessibilityAddTraits(on ? .isSelected : [])
                                .sensoryFeedback(.selection, trigger: on)
                            }
                        }
                        .rookRow()
                    } else {
                        Stepper(value: $editor.timesPerWeek, in: 1...7) {
                            Text("\(editor.timesPerWeek)× per week").monospacedDigit()
                        }
                        .rookRow()
                    }
                }

                Section {
                    ForEach(Array(editor.exercises.enumerated()), id: \.element.exerciseId) { index, exercise in
                        PlanExerciseRow(
                            exercise: exercise,
                            onSets: { editor.setSets($0, at: index) },
                            onReps: { editor.setReps($0, at: index) },
                            onDuration: { editor.setDuration($0, at: index) }
                        )
                    }
                    .onDelete { editor.remove(at: $0) }
                    .onMove { editor.move(from: $0, to: $1) }
                    .rookRow()
                    NavigationLink(value: EditorRoute.exercises) {
                        Label(editor.exercises.isEmpty ? "Add exercises" : "Add or remove exercises", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.primaryLight)
                    }
                    .rookRow()
                    .accessibilityIdentifier("planWorkout.addExercises")
                    NavigationLink(value: EditorRoute.pastWorkout) {
                        Label("Start from a past workout", systemImage: "clock.arrow.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.primaryLight)
                    }
                    .rookRow()
                } header: {
                    Text("Exercises")
                }
            }
            .listStyle(.insetGrouped)
            .rookListStyle()
            .navigationTitle(editor.isNew ? "New Workout" : "Edit Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onSave(editor.draft)
                        dismiss()
                    }
                    .disabled(!editor.canSave)
                    .accessibilityIdentifier("planWorkout.done")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let hint = editor.validationMessage {
                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(Theme.Spacing.s)
                        .background(Theme.background)
                }
            }
            .navigationDestination(for: EditorRoute.self) { route in
                switch route {
                case .exercises:
                    ExercisePickerList(search: editor.search, contains: editor.contains, toggle: editor.toggle)
                        .navigationTitle("Choose Exercises")
                        .navigationBarTitleDisplayMode(.inline)
                        .safeAreaInset(edge: .bottom) {
                            Button("Done · \(editor.exercises.count) exercise\(editor.exercises.count == 1 ? "" : "s")") { path.removeLast() }
                                .buttonStyle(.rookPrimary)
                                .padding(Theme.Spacing.m)
                                .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
                        }
                case .pastWorkout:
                    HistoryView(model: makeHistory(), unit: unit) { workout in
                        editor.loadPastWorkout(workout)
                        path.removeLast()
                    }
                }
            }
        }
        .presentationBackground(Theme.background)
    }
}

/// An exercise in a plan workout with its target sets × reps (or duration).
private struct PlanExerciseRow: View {
    let exercise: WorkoutExercise
    let onSets: (Int) -> Void
    let onReps: (Int) -> Void
    let onDuration: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(exercise.exerciseName).font(.subheadline.weight(.semibold))
            if exercise.modality.isTimed {
                Stepper(value: Binding(get: { exercise.durationSeconds ?? 60 }, set: onDuration), in: 5...3600, step: 15) {
                    Text("\(exercise.durationSeconds ?? 60) seconds").font(.subheadline.monospacedDigit())
                }
            } else {
                Stepper(value: Binding(get: { exercise.sets ?? WorkoutExercise.defaultSets }, set: onSets), in: 1...20) {
                    Text("\(exercise.sets ?? WorkoutExercise.defaultSets) sets").font(.subheadline.monospacedDigit())
                }
                Stepper(value: Binding(get: { exercise.reps ?? WorkoutExercise.defaultReps }, set: onReps), in: 1...100) {
                    Text("\(exercise.reps ?? WorkoutExercise.defaultReps) reps").font(.subheadline.monospacedDigit())
                }
            }
        }
        .padding(.vertical, 2)
    }
}
