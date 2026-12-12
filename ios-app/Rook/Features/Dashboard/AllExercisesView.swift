import RookFeatures
import RookModels
import SwiftUI

/// Every exercise the user has performed, newest first, with search and muscle-group chips (filtered in
/// memory). A row opens the exercise's trend.
struct AllExercisesView: View {
    @State private var model: AllExercisesModel

    init(model: AllExercisesModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            if !model.availableGroups.isEmpty {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Spacing.s) {
                            Button("All") { model.muscleGroup = nil }
                                .buttonStyle(ChipStyle(isSelected: model.muscleGroup == nil))
                            ForEach(model.availableGroups, id: \.value) { group in
                                Button(group.label) { model.muscleGroup = group.value }
                                    .buttonStyle(ChipStyle(isSelected: model.muscleGroup == group.value))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                }
            }
            let rows = model.filtered
            if rows.isEmpty {
                EmptyStateView(
                    systemImage: model.exercises.isEmpty ? "dumbbell" : "magnifyingglass",
                    title: model.exercises.isEmpty ? "No exercises yet" : "No matching exercises",
                    message: model.exercises.isEmpty ? "Finish a workout and your exercises show up here." : "Try a different search or muscle group."
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(rows) { exercise in
                        NavigationLink(value: AppRoute.exerciseTrend(id: exercise.id, name: exercise.exerciseName)) {
                            RecentExerciseRow(exercise: exercise, showsChevron: false)
                        }
                        .rookRow()
                    }
                } footer: {
                    Text("\(rows.count) exercise\(rows.count == 1 ? "" : "s")")
                }
            }
        }
        .listStyle(.insetGrouped)
        .rookListStyle()
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search your exercises")
        .navigationTitle("All Exercises")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.default, value: model.muscleGroup)
        .task { await model.loadMuscleGroups() }
        .accessibilityIdentifier("allExercises")
    }
}
