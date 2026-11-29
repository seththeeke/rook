import RookFeatures
import RookModels
import SwiftUI

/// First-run: choose the equipment you have. Creates "My Gym" and completes onboarding.
struct OnboardingView: View {
    let appModel: AppModel
    @State private var model: OnboardingModel

    init(appModel: AppModel, model: OnboardingModel) {
        self.appModel = appModel
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Text("What equipment do you have?")
                            .font(.largeTitle.bold())
                        Text("Rook uses this to suggest exercises you can actually do. You can change it later.")
                            .foregroundStyle(Theme.textSecondary)
                    }

                    EquipmentPicker(selected: $model.selected)

                    if let error = model.errorMessage {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(Theme.danger)
                    }
                }
                .padding(Theme.Spacing.l)
            }

            VStack(spacing: Theme.Spacing.s) {
                RookButton(title: "Continue", isLoading: model.isWorking) { finish(skip: false) }
                    .buttonStyle(.rookPrimary)
                    .disabled(!model.canFinish)
                Button("Skip, I have everything") { finish(skip: true) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .disabled(model.isWorking)
            }
            .padding(Theme.Spacing.l)
            .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
        }
        .background(Theme.background.ignoresSafeArea())
        .accessibilityIdentifier("onboarding")
    }

    private func finish(skip: Bool) {
        Task {
            do {
                let profile = skip ? try await model.skip() : try await model.finish()
                if let profile { appModel.completeOnboarding(with: profile) }
            } catch {
                await appModel.sessionExpired()
            }
        }
    }
}

/// Equipment presets (Commercial / Home / Minimalist) plus a tile per equipment type. Shared by
/// onboarding and the gym editor in Profile.
struct EquipmentPicker: View {
    @Binding var selected: Set<EquipmentType>

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            HStack(spacing: Theme.Spacing.s) {
                ForEach(EquipmentType.Preset.allCases, id: \.self) { preset in
                    Button(preset.rawValue.capitalized) { selected = Set(preset.equipment) }
                        .buttonStyle(ChipStyle(isSelected: selected == Set(preset.equipment)))
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Theme.Spacing.m) {
                ForEach(EquipmentType.allCases, id: \.self) { type in
                    EquipmentTile(type: type, isSelected: selected.contains(type)) {
                        if selected.contains(type) { selected.remove(type) } else { selected.insert(type) }
                    }
                }
            }
        }
    }
}

private struct EquipmentTile: View {
    let type: EquipmentType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.s) {
                Image(systemName: type.symbol)
                    .font(.title2)
                Text(type.label)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 92)
            .foregroundStyle(isSelected ? Theme.primaryLight : Theme.textSecondary)
            .background(isSelected ? Theme.primary.opacity(0.16) : Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card)
                    .strokeBorder(isSelected ? Theme.primary : Theme.border, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

extension EquipmentType {
    var symbol: String {
        switch self {
        case .dumbbells: "dumbbell.fill"
        case .freeWeights: "scalemass.fill"
        case .cables: "cable.connector"
        case .weightRack: "square.grid.3x1.below.line.grid.1x2"
        case .cardio: "figure.run"
        case .machines: "gearshape.2.fill"
        }
    }
}

/// Pill-shaped selectable chip (filters, presets, quick prompts).
struct ChipStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? .white : Theme.textSecondary)
            .background(isSelected ? Theme.primary : Theme.surfaceElevated, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? .clear : Theme.border))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
