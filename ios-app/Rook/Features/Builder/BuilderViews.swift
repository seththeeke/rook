import RookFeatures
import RookFormatting
import RookModels
import SwiftUI

enum BuilderStep: Hashable {
    case ai, manual, pastWorkout, sauna, review, plan
}

/// Full-screen flow: New workout → AI / Manual / Past workout → Review → Start.
struct BuilderFlowView: View {
    @State private var model: BuilderModel
    @State private var aiConsent: AIConsentModel
    @State private var path: [BuilderStep] = []
    let makeHistory: () -> HistoryModel
    let onStarted: (WorkoutInstance) async -> Void
    /// A sauna session was logged (already completed; no workout screen).
    let onSaunaLogged: (WorkoutInstance) -> Void
    /// A new plan for "Plan a schedule" (FeatureFlags.workoutPlans).
    let makePlanBuilder: () -> PlanBuilderModel
    let onPlanSaved: (WorkoutPlan) -> Void
    @Environment(\.dismiss) private var dismiss

    init(
        model: BuilderModel,
        aiConsent: AIConsentModel,
        makeHistory: @escaping () -> HistoryModel,
        onStarted: @escaping (WorkoutInstance) async -> Void,
        onSaunaLogged: @escaping (WorkoutInstance) -> Void,
        makePlanBuilder: @escaping () -> PlanBuilderModel,
        onPlanSaved: @escaping (WorkoutPlan) -> Void
    ) {
        _model = State(initialValue: model)
        _aiConsent = State(initialValue: aiConsent)
        self.makeHistory = makeHistory
        self.onStarted = onStarted
        self.onSaunaLogged = onSaunaLogged
        self.makePlanBuilder = makePlanBuilder
        self.onPlanSaved = onPlanSaved
    }

    var body: some View {
        NavigationStack(path: $path) {
            NewWorkoutView(model: model, go: { path.append($0) }, quickStart: quickStart)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }.accessibilityIdentifier("builder.close")
                    }
                }
                .navigationDestination(for: BuilderStep.self) { step in
                    switch step {
                    case .ai:
                        if aiConsent.isGranted {
                            AIWorkoutView(model: model) { path.append(.review) }
                        } else {
                            AIConsentGateView(
                                consent: aiConsent,
                                onAllowed: { model.aiAllowed = true },
                                onBuildManually: {
                                    path.removeLast()
                                    path.append(.manual)
                                }
                            )
                            .navigationTitle("AI Workout")
                            .navigationBarTitleDisplayMode(.inline)
                        }
                    case .manual:
                        SelectExercisesView(model: model) { path.append(.review) }
                    case .pastWorkout:
                        HistoryView(model: makeHistory(), unit: model.unit) { workout in
                            model.loadPastWorkout(workout)
                            path.append(.review)
                        }
                    case .sauna:
                        SaunaLogView(model: model.makeSaunaLog(), onLogged: onSaunaLogged)
                    case .plan:
                        PlanBuilderView(model: makePlanBuilder(), makeHistory: makeHistory, unit: model.unit, onSaved: onPlanSaved)
                    case .review:
                        ReviewWorkoutView(model: model, onEditManually: {
                            model.convertToManual()
                            path.append(.manual)
                        }, onStart: start)
                    }
                }
        }
        .task {
            async let gyms: Void = model.loadGyms()
            async let recent: Void = model.loadRecentWorkouts()
            async let plan: Void = loadPlanQuickStarts()
            _ = await (gyms, recent, plan)
        }
        .interactiveDismissDisabled(model.isStarting || model.isGenerating)
    }

    private func loadPlanQuickStarts() async {
        if FeatureFlags.workoutPlans { await model.loadPlanQuickStarts() }
    }

    private func quickStart(_ workout: WorkoutInstance) {
        Task {
            if let started = await model.quickStart(workout) {
                await onStarted(started)
            }
        }
    }

    private func start() {
        Task {
            if let workout = await model.startWorkout() {
                await onStarted(workout)
            }
        }
    }
}

// MARK: - New workout

private struct NewWorkoutView: View {
    let model: BuilderModel
    let go: (BuilderStep) -> Void
    let quickStart: (WorkoutInstance) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.m) {
                GymPicker(model: model)
                Text("How do you want to build it?")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Theme.Spacing.s)
                OptionCard(
                    icon: "wand.and.stars", title: "Generate with AI",
                    subtitle: "Describe the workout you want", prominent: true
                ) { go(.ai) }
                .accessibilityIdentifier("builder.ai")
                OptionCard(icon: "plus", title: "Build it yourself", subtitle: "Pick exercises from the catalog") {
                    if model.source == .aiGenerated { model.clear() }
                    go(.manual)
                }
                .accessibilityIdentifier("builder.manual")
                OptionCard(icon: "clock.arrow.circlepath", title: "Repeat a past workout", subtitle: "Start from something you've done") {
                    go(.pastWorkout)
                }
                .accessibilityIdentifier("builder.past")
                OptionCard(icon: "flame.fill", title: "Sauna", subtitle: "Log a sauna session", tint: Theme.accentOrange) {
                    go(.sauna)
                }
                .accessibilityIdentifier("builder.sauna")
                if FeatureFlags.workoutPlans {
                    OptionCard(icon: "calendar.badge.plus", title: "Plan a schedule", subtitle: "Map out workouts for the weeks ahead", tint: Theme.accentGreen) {
                        go(.plan)
                    }
                    .accessibilityIdentifier("builder.plan")
                }

                QuickStartSection(model: model, quickStart: quickStart)
            }
            .padding(Theme.Spacing.m)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("New Workout")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Recent workouts that start immediately with one tap (no review step).
private struct QuickStartSection: View {
    let model: BuilderModel
    let quickStart: (WorkoutInstance) -> Void

    var body: some View {
        if !model.hasLoadedRecent {
            ProgressView()
                .tint(Theme.primaryLight)
                .frame(maxWidth: .infinity)
                .padding(.top, Theme.Spacing.l)
        } else if !model.recentWorkouts.isEmpty || !model.planQuickStarts.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Quick start").font(.title3.bold())
                    Spacer()
                    Text("Tap to begin").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, Theme.Spacing.l)

                if let error = model.startError, model.quickStartingId == nil {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }

                VStack(spacing: Theme.Spacing.s) {
                    ForEach(model.planQuickStarts) { item in
                        QuickStartRow(
                            plan: item,
                            isStarting: model.quickStartingId == item.id,
                            isDisabled: model.quickStartingId != nil || model.isStarting
                        ) { quickStart(item.workout) }
                        .accessibilityIdentifier("builder.quickStart.plan.\(item.id)")
                    }
                    ForEach(model.recentWorkouts) { workout in
                        QuickStartRow(
                            workout: workout,
                            isStarting: model.quickStartingId == workout.id,
                            isDisabled: model.quickStartingId != nil || model.isStarting
                        ) { quickStart(workout) }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("builder.quickStart")
        }
    }
}

private struct QuickStartRow: View {
    let title: String
    let subtitle: String
    /// Small tag after the title (e.g. "In plan").
    var tag: String?
    let isStarting: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        if let tag {
                            Text(tag)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .foregroundStyle(Theme.accentGreen)
                                .background(Theme.accentGreen.opacity(0.16), in: Capsule())
                                .fixedSize()
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: Theme.Spacing.s)
                ZStack {
                    Circle().fill(Theme.accentGradient)
                    if isStarting {
                        ProgressView().tint(.white).controlSize(.small)
                    } else {
                        Image(systemName: "play.fill").font(.footnote.weight(.bold)).foregroundStyle(.white)
                    }
                }
                .frame(width: 38, height: 38)
                .shadow(color: Theme.primary.opacity(0.35), radius: 8, y: 3)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, 12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.border))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled && !isStarting ? 0.5 : 1)
        .accessibilityLabel("Start \(title)\(tag.map { ", \($0)" } ?? ""), \(subtitle)")
        .accessibilityHint("Starts this workout right away")
    }
}

extension QuickStartRow {
    /// A recent workout: "4 exercises · Yesterday · Gym".
    init(workout: WorkoutInstance, isStarting: Bool, isDisabled: Bool, action: @escaping () -> Void) {
        let count = workout.exercises.count
        var parts = [count == 1 ? "1 exercise" : "\(count) exercises", RookFormat.relativeDay(workout.completedAt ?? workout.startedAt)]
        if let gym = workout.gymName { parts.append(gym) }
        self.init(
            title: WorkoutPresentation.title(for: workout), subtitle: parts.joined(separator: " · "),
            isStarting: isStarting, isDisabled: isDisabled, action: action
        )
    }

    /// A workout from the active plan: "Today · 5 exercises" or "Mon · Thu · 5 exercises".
    init(plan item: PlanQuickStart, isStarting: Bool, isDisabled: Bool, action: @escaping () -> Void) {
        let count = item.workout.exercises.count
        let when = item.isScheduledToday ? "Today" : item.schedule.summary
        self.init(
            title: item.name, subtitle: "\(when) · \(count == 1 ? "1 exercise" : "\(count) exercises")", tag: "In plan",
            isStarting: isStarting, isDisabled: isDisabled, action: action
        )
    }
}

private struct OptionCard: View {
    let icon: String
    let title: String
    let subtitle: String
    var prominent = false
    var tint: Color = Theme.primaryLight
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(prominent ? .white : tint)
                    .frame(width: 52, height: 52)
                    .background(prominent ? AnyShapeStyle(.white.opacity(0.18)) : AnyShapeStyle(Theme.surfaceElevated), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(prominent ? .white.opacity(0.8) : Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").opacity(0.6)
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(Theme.Spacing.m)
            .background {
                if prominent {
                    RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.accentGradient)
                } else {
                    RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.surface)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(prominent ? .clear : Theme.border))
            .shadow(color: Theme.primary.opacity(prominent ? 0.35 : 0), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
    }
}

/// Gym selector (hidden when the user has no gyms).
private struct GymPicker: View {
    @Bindable var model: BuilderModel

    var body: some View {
        if !model.gyms.isEmpty {
            Menu {
                Picker("Gym", selection: $model.selectedGymId) {
                    ForEach(model.gyms) { gym in Text(gym.name).tag(Optional(gym.gymId)) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                    Text(model.selectedGym?.name ?? "Choose gym")
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityLabel("Gym: \(model.selectedGym?.name ?? "none")")
        }
    }
}

// MARK: - AI

private struct AIWorkoutView: View {
    @Bindable var model: BuilderModel
    let onGenerated: () -> Void
    @FocusState private var promptFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                GymPicker(model: model)
                Text("Describe your workout")
                    .font(.title2.bold())
                TextField("e.g. Upper body, 45 minutes, focus on chest", text: $model.prompt, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(Theme.Spacing.m)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(promptFocused ? Theme.primary : Theme.border))
                    .focused($promptFocused)
                    .disabled(model.isGenerating)
                    .accessibilityIdentifier("ai.prompt")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.s) {
                        ForEach(BuilderModel.quickPrompts, id: \.self) { chip in
                            Button(chip) { model.appendQuickPrompt(chip) }
                                .buttonStyle(ChipStyle(isSelected: false))
                        }
                    }
                }
                .disabled(model.isGenerating)

                if model.isGenerating {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        ForEach(Array(model.aiProgress.enumerated()), id: \.offset) { index, message in
                            HStack(spacing: Theme.Spacing.s) {
                                if index == model.aiProgress.count - 1 {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.primaryLight)
                                }
                                Text(message).font(.subheadline)
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                        if model.aiProgress.isEmpty {
                            HStack { ProgressView().controlSize(.small); Text("Starting…").font(.subheadline) }
                        }
                    }
                    .rookCard()
                    .animation(.easeOut, value: model.aiProgress)
                    .accessibilityIdentifier("ai.progress")
                }

                if let error = model.aiError {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.danger)
                }

                AIReviewNotice()
                    .padding(.top, Theme.Spacing.s)
            }
            .padding(Theme.Spacing.m)
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if model.isGenerating {
                    Button("Cancel") { model.cancelGeneration() }
                        .buttonStyle(.rookSecondary)
                } else {
                    Button {
                        promptFocused = false
                        Task { if await model.generate() { onGenerated() } }
                    } label: {
                        Label("Generate Workout", systemImage: "sparkles")
                    }
                    .buttonStyle(.rookPrimary)
                    .disabled(!model.canGenerate)
                    .accessibilityIdentifier("ai.generate")
                }
            }
            .padding(Theme.Spacing.m)
            .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("AI Workout")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if !model.isGenerating { promptFocused = true } }
    }
}

// MARK: - Manual

private struct SelectExercisesView: View {
    @Bindable var model: BuilderModel
    let onReview: () -> Void

    var body: some View {
        ExercisePickerList(search: model.search, contains: model.contains, toggle: model.toggle)
            .navigationTitle("Choose Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Review \(model.exercises.count) exercise\(model.exercises.count == 1 ? "" : "s")", action: onReview)
                    .buttonStyle(.rookPrimary)
                    .disabled(model.exercises.isEmpty)
                    .padding(Theme.Spacing.m)
                    .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
                    .accessibilityIdentifier("manual.review")
            }
    }
}

/// Searchable catalog with muscle-group chips; tapping a row adds or removes it (builder and plans).
struct ExercisePickerList: View {
    @Bindable var search: ExerciseSearchModel
    let contains: (String) -> Bool
    let toggle: (ExerciseCatalogItem) -> Void

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.s) {
                        Button("All") { search.muscleGroup = nil }
                            .buttonStyle(ChipStyle(isSelected: search.muscleGroup == nil))
                        ForEach(ExerciseSearchModel.muscleGroups, id: \.value) { group in
                            Button(group.label) { search.muscleGroup = group.value }
                                .buttonStyle(ChipStyle(isSelected: search.muscleGroup == group.value))
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
            }
            if let error = search.errorMessage {
                ErrorStateView(message: error) { search.retry() }
                    .listRowBackground(Color.clear)
            } else if search.results.isEmpty && !search.isLoading {
                EmptyStateView(systemImage: "magnifyingglass", title: "No exercises found", message: "Try a different search or muscle group.")
                    .listRowBackground(Color.clear)
            } else {
                ForEach(search.results) { item in
                    let added = contains(item.exerciseId)
                    Button { toggle(item) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.subheadline.weight(.semibold))
                                Text(subtitle(for: item)).font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: added ? "checkmark.circle.fill" : "plus.circle")
                                .font(.title3)
                                .foregroundStyle(added ? Theme.primaryLight : Theme.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(added ? .isSelected : [])
                    .sensoryFeedback(.selection, trigger: added)
                    .rookRow()
                }
            }
        }
        .listStyle(.insetGrouped)
        .rookListStyle()
        .overlay { if search.isLoading && search.results.isEmpty { ProgressView() } }
        .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
        .task { await search.loadIfNeeded() }
    }

    private func subtitle(for item: ExerciseCatalogItem) -> String {
        let muscle = (item.muscleGroup ?? item.muscleGroups?.first ?? "").capitalized
        let kind = item.modality.isTimed ? "Timed" : "Sets & reps"
        return [muscle, kind].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - Review

private struct ReviewWorkoutView: View {
    @Bindable var model: BuilderModel
    let onEditManually: () -> Void
    let onStart: () -> Void
    @State private var swapIndex: Int?

    var body: some View {
        List {
            Section {
                GymPicker(model: model)
                if model.source == .aiGenerated, let prompt = model.aiPrompt {
                    Label(prompt, systemImage: "sparkles")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                if model.source == .aiGenerated {
                    AIReviewNotice()
                }
            }
            .rookRow()
            Section {
                ForEach(Array(model.exercises.enumerated()), id: \.element.exerciseId) { index, exercise in
                    ReviewRow(
                        exercise: exercise,
                        isAI: model.source == .aiGenerated,
                        isSelected: model.selectedForRegenerate.contains(index),
                        onToggleSelect: { model.toggleRegenerateSelection(index) },
                        onSets: { model.setSets($0, at: index) },
                        onReps: { model.setReps($0, at: index) },
                        onDuration: { model.setDuration($0, at: index) }
                    )
                    .rookRow()
                    .swipeActions(edge: .leading) {
                        Button("Swap") { swapIndex = index }.tint(Theme.primary)
                    }
                }
                .onMove { model.move(from: $0, to: $1) }
                .onDelete { model.remove(at: $0) }
            } header: {
                Text("\(model.exercises.count) exercises")
            } footer: {
                Text("Hold and drag to reorder. Swipe left to remove, right to swap.")
            }

            if !model.exercises.isEmpty {
                Section {
                    WorkoutHeatmapSection(heatmap: model.heatmap)
                        .accessibilityIdentifier("review.heatmap")
                } header: {
                    Text("Muscle Focus")
                } footer: {
                    Text("Red = \(model.heatmap.heatmap.sessionTarget.formatted(.number.precision(.fractionLength(0...1)))) weighted sets in this workout.")
                }
                .rookRow()
            }

            if model.source == .aiGenerated {
                Section {
                    Button {
                        Task { await model.regenerateSelected() }
                    } label: {
                        HStack {
                            if model.isRegenerating { ProgressView().controlSize(.small) }
                            Label(
                                model.selectedForRegenerate.isEmpty ? "Select exercises to replace" : "Replace \(model.selectedForRegenerate.count) with AI",
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                        }
                    }
                    .disabled(!model.canRegenerate)
                    if let error = model.regenerateError {
                        Text(error).font(.footnote).foregroundStyle(Theme.danger)
                    }
                    Button("Edit in manual builder", action: onEditManually)
                }
            } else {
                Section { Button("Add more exercises", action: onEditManually) }
            }

            if let notice = model.duplicateNotice {
                Text(notice).font(.footnote).foregroundStyle(Theme.warning)
            }
            if let error = model.startError {
                Text(error).font(.footnote).foregroundStyle(Theme.danger)
            }
        }
        .listStyle(.insetGrouped)
        .rookListStyle()
        // Recalculate whenever the calculation inputs change; a newer change cancels the pending request.
        .task(id: WorkoutHeatmapRequest(exercises: model.exercises)) {
            await model.heatmap.refresh(for: model.exercises)
        }
        .navigationTitle("Review Workout")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            RookButton(title: "Start Workout", isLoading: model.isStarting, action: onStart)
                .buttonStyle(.rookSuccess)
                .disabled(!model.canStart)
                .padding(Theme.Spacing.m)
                .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
                .accessibilityIdentifier("review.start")
        }
        .sheet(item: Binding(get: { swapIndex.map(SwapTarget.init) }, set: { swapIndex = $0?.index })) { target in
            SwapExerciseSheet(search: model.makeSearch()) { item in
                if model.swap(at: target.index, with: item) { swapIndex = nil }
            }
        }
    }

    private struct SwapTarget: Identifiable {
        let index: Int
        var id: Int { index }
    }
}

private struct ReviewRow: View {
    let exercise: WorkoutExercise
    let isAI: Bool
    let isSelected: Bool
    let onToggleSelect: () -> Void
    let onSets: (Int) -> Void
    let onReps: (Int) -> Void
    let onDuration: (Int) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.s) {
            if isAI {
                Button(action: onToggleSelect) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Theme.primaryLight : Theme.textTertiary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isSelected ? "Selected for replacement" : "Select for replacement")
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(exercise.exerciseName).font(.subheadline.weight(.semibold))
                if exercise.modality.isTimed {
                    Stepper(value: Binding(get: { exercise.durationSeconds ?? 60 }, set: onDuration), in: 5...3600, step: 15) {
                        Text("\(exercise.durationSeconds ?? 60) seconds").font(.subheadline.monospacedDigit())
                    }
                } else {
                    Stepper(value: Binding(get: { exercise.sets ?? 3 }, set: onSets), in: 1...20) {
                        Text("\(exercise.sets ?? 3) sets").font(.subheadline.monospacedDigit())
                    }
                    Stepper(value: Binding(get: { exercise.reps ?? 8 }, set: onReps), in: 1...100) {
                        Text("\(exercise.reps ?? 8) reps").font(.subheadline.monospacedDigit())
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct SwapExerciseSheet: View {
    @State var search: ExerciseSearchModel
    let onChoose: (ExerciseCatalogItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(search.results) { item in
                Button { onChoose(item) } label: {
                    VStack(alignment: .leading) {
                        Text(item.name).font(.subheadline.weight(.semibold))
                        Text((item.muscleGroup ?? "").capitalized).font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .rookRow()
            }
            .overlay {
                if search.isLoading && search.results.isEmpty { ProgressView() }
                if let error = search.errorMessage { ErrorStateView(message: error) { search.retry() } }
            }
            .rookListStyle()
            .searchable(text: $search.query, prompt: "Search exercises")
            .navigationTitle("Swap Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task { await search.loadIfNeeded() }
        }
    }
}
