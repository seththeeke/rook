import RookFeatures
import RookModels
import SwiftUI

struct SettingsView: View {
    @State private var model: SettingsModel
    @State private var aiConsent: AIConsentModel
    @State private var confirmingSignOut = false
    @State private var showingDelete = false

    let onSignOut: () async -> Void

    init(model: SettingsModel, aiConsent: AIConsentModel, onSignOut: @escaping () async -> Void) {
        _model = State(initialValue: model)
        _aiConsent = State(initialValue: aiConsent)
        self.onSignOut = onSignOut
    }

    var body: some View {
        Form {
            if let error = model.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(Theme.danger)
                        .rookRow()
                }
            }

            Section {
                Picker("Weight unit", selection: Binding(
                    get: { model.weightUnit },
                    set: { unit in Task { await model.setWeightUnit(unit) } }
                )) {
                    Text("Pounds (lbs)").tag(WeightUnit.lbs)
                    Text("Kilograms (kg)").tag(WeightUnit.kg)
                }
                .disabled(model.isSavingUnit)
                .accessibilityIdentifier("settings.unit")
                .rookRow()
            } header: {
                Text("Workouts")
            } footer: {
                Text("Used when logging weights and generating workouts.")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { aiConsent.isGranted },
                    set: { granted in Task { await aiConsent.set(granted) } }
                )) {
                    Label("AI Workout Builder", systemImage: "sparkles")
                }
                .tint(Theme.primary)
                .disabled(aiConsent.isSaving)
                .accessibilityIdentifier("settings.aiConsent")
                .rookRow()
                if let error = aiConsent.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(Theme.danger).rookRow()
                }
            } header: {
                Text("AI")
            } footer: {
                Text("When on, Rook sends your request, gym equipment, goals and recent workouts to Amazon Bedrock to build workouts. When off, nothing is shared and the AI builder is unavailable.")
            }

            if let biometry = model.biometry {
                Section {
                    Toggle(isOn: Binding(
                        get: { model.biometricEnabled },
                        set: { enabled in Task { await model.setBiometricEnabled(enabled) } }
                    )) {
                        Label("Unlock with \(biometry.label)", systemImage: biometry == .touchID ? "touchid" : "faceid")
                    }
                    .tint(Theme.primary)
                    .rookRow()
                } header: {
                    Text("Security")
                } footer: {
                    Text("Require \(biometry.label) when opening Rook.")
                }
            }

            Section {
                Button("Sign Out") { confirmingSignOut = true }
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityIdentifier("settings.signOut")
                    .rookRow()
                Button("Delete Account", role: .destructive) {
                    model.deleteAcknowledged = false
                    showingDelete = true
                }
                .rookRow()
            }

            Section {
                Link(destination: LegalDocuments.supportURL) { legalRow("Support", icon: "questionmark.circle") }
                    .rookRow()
                Link(destination: LegalDocuments.privacyURL) { legalRow("Privacy Policy", icon: "hand.raised") }
                    .rookRow()
                Link(destination: LegalDocuments.termsURL) { legalRow("Terms of Use", icon: "doc.text") }
                    .rookRow()
            } header: {
                Text("Help & Legal")
            }

            Section {
                LabeledContent("Version", value: model.appVersion)
                    .rookRow()
            }
        }
        .rookListStyle()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Sign out of Rook?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) { Task { await onSignOut() } }
        }
        .sheet(isPresented: $showingDelete) {
            DeleteAccountSheet(model: model)
                .presentationDetents([.medium])
        }
    }
}

private func legalRow(_ title: String, icon: String) -> some View {
    HStack {
        Label(title, systemImage: icon).foregroundStyle(Theme.textPrimary)
        Spacer()
        Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(Theme.textSecondary)
    }
}

private struct DeleteAccountSheet: View {
    @Bindable var model: SettingsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text("Delete your account?")
                .font(.title2.bold())
            Text("This permanently deletes your account, workouts, and progress. This can't be undone.")
                .foregroundStyle(Theme.textSecondary)
            Toggle(isOn: $model.deleteAcknowledged) {
                Text("I understand my account and data will be permanently deleted.")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .tint(Theme.danger)
            if let error = model.errorMessage {
                Text(error).font(.footnote).foregroundStyle(Theme.danger)
            }
            Spacer()
            RookButton(title: "Delete Account", isLoading: model.isDeleting) {
                Task { await model.deleteAccount() }
            }
            .buttonStyle(.rookDestructive)
            .disabled(!model.deleteAcknowledged)
            Button("Cancel") { dismiss() }
                .frame(maxWidth: .infinity)
                .disabled(model.isDeleting)
        }
        .padding(Theme.Spacing.l)
        .background(Theme.surface.ignoresSafeArea())
        .interactiveDismissDisabled(model.isDeleting)
    }
}
