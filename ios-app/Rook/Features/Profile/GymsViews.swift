import RookFeatures
import RookModels
import SwiftUI

/// Profile's Gyms card: every gym with its equipment, the default marked, tap to edit, plus Add Gym.
struct GymsCard: View {
    let model: GymsModel
    @State private var editing: GymEditorTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                Label("Gyms", systemImage: "dumbbell.fill")
                    .font(.headline)
                    .labelStyle(TintedIconLabelStyle(tint: Theme.primaryLight))
                Spacer()
                Button {
                    editing = GymEditorTarget(gym: nil)
                } label: {
                    Label("Add Gym", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(Theme.primaryLight)
                .accessibilityIdentifier("gyms.add")
            }

            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, Theme.Spacing.m)
            case .failed(let message):
                ErrorStateView(message: message) { Task { await model.load() } }
            case .loaded:
                if let error = model.actionError {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }
                ForEach(model.sortedGyms, id: \.gymId) { gym in
                    Button { editing = GymEditorTarget(gym: gym) } label: { row(gym) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("gyms.row.\(gym.gymId)")
                    if gym.gymId != model.sortedGyms.last?.gymId { Divider() }
                }
                if model.gyms.isEmpty {
                    Text("Add the gym you train at so Rook can suggest exercises you can actually do.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .rookCard()
        // A container element keeps the rows' and button's own identifiers (a bare identifier on the
        // card would be applied to every child).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.gyms")
        .task { await model.load() }
        .sheet(item: $editing) { target in
            GymEditorSheet(gyms: model, editor: GymEditorModel(gym: target.gym))
        }
    }

    private func row(_ gym: Gym) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(gym.name).font(.subheadline.weight(.semibold))
                    if model.isDefault(gym) {
                        Text("Default")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .foregroundStyle(Theme.primaryLight)
                            .background(Theme.primary.opacity(0.18), in: Capsule())
                    }
                }
                Text(EquipmentType.summary(gym.equipmentTypes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit this gym")
    }
}

/// Identifies the sheet: a gym to edit, or nil to add one.
private struct GymEditorTarget: Identifiable {
    let gym: Gym?
    var id: String { gym?.gymId ?? "new" }
}

/// Add or edit a gym: name, equipment (same picker as onboarding), make default, delete.
struct GymEditorSheet: View {
    let gyms: GymsModel
    @State var editor: GymEditorModel
    @State private var confirmingDelete = false
    @State private var isDeleting = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Text("Name").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                        TextField("e.g. Iron Works Gym", text: $editor.name)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .focused($nameFocused)
                            .padding(Theme.Spacing.m)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(nameFocused ? Theme.primary : Theme.border))
                            .accessibilityIdentifier("gymEditor.name")
                        if editor.trimmedName.count > GymEditorModel.maxNameLength {
                            Text("Keep it under \(GymEditorModel.maxNameLength) characters.")
                                .font(.footnote).foregroundStyle(Theme.danger)
                        }
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Text("Equipment").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                        Text("Rook uses this to suggest exercises you can do here.")
                            .font(.footnote).foregroundStyle(Theme.textSecondary)
                        EquipmentPicker(selected: $editor.selected)
                        if editor.selected.isEmpty {
                            Text("Pick at least one.").font(.footnote).foregroundStyle(Theme.danger)
                        }
                    }

                    if let error = gyms.actionError {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.danger)
                    }

                    if let gym = editor.gym {
                        VStack(spacing: Theme.Spacing.s) {
                            if !gyms.isDefault(gym) {
                                Button {
                                    Task { await gyms.makeDefault(gym) }
                                } label: {
                                    Label("Make Default Gym", systemImage: "star")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.rookSecondary)
                                .accessibilityIdentifier("gymEditor.makeDefault")
                            }
                            Button(role: .destructive) {
                                confirmingDelete = true
                            } label: {
                                Label("Delete Gym", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.rookSecondary)
                            .disabled(!gyms.canDelete || isDeleting)
                            .accessibilityIdentifier("gymEditor.delete")
                            if !gyms.canDelete {
                                Text("You need at least one gym.")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .padding(Theme.Spacing.l)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(editor.isNew ? "Add Gym" : "Edit Gym")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(editor.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if editor.isSaving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            Task { if await editor.save(using: gyms) { dismiss() } }
                        }
                        .fontWeight(.semibold)
                        .disabled(!editor.canSave)
                        .accessibilityIdentifier("gymEditor.save")
                    }
                }
            }
            .confirmationDialog("Delete \(editor.gym?.name ?? "this gym")?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Gym", role: .destructive) {
                    guard let gym = editor.gym else { return }
                    Task {
                        isDeleting = true
                        let deleted = await gyms.delete(gym)
                        isDeleting = false
                        if deleted { dismiss() }
                    }
                }
            } message: {
                Text("Past workouts keep their gym name. This can't be undone.")
            }
            .onAppear { if editor.isNew { nameFocused = true } }
        }
        .interactiveDismissDisabled(editor.isSaving || isDeleting)
    }
}
