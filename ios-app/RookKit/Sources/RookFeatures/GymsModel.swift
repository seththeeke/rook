import Foundation
import Observation
import RookModels
import RookNetworking

/// The Profile screen's Gyms card: list, add, edit, delete, and choose the default gym.
///
/// The builder preselects the default gym and the AI builder uses its equipment, so the user always keeps
/// at least one gym, and deleting the default promotes another one.
@MainActor
@Observable
public final class GymsModel {
    public enum LoadState: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var state: LoadState = .loading
    public private(set) var gyms: [Gym] = []
    public private(set) var defaultGymId: String?
    /// Error from the last add / edit / delete / make-default, shown in the card.
    public private(set) var actionError: String?

    private let api: RookAPI
    private let onProfileChanged: @MainActor (UserProfile) -> Void
    private let onSessionExpired: @MainActor () async -> Void

    public init(
        api: RookAPI,
        onProfileChanged: @escaping @MainActor (UserProfile) -> Void,
        onSessionExpired: @escaping @MainActor () async -> Void
    ) {
        self.api = api
        self.onProfileChanged = onProfileChanged
        self.onSessionExpired = onSessionExpired
    }

    /// The default gym first, then the rest by name.
    public var sortedGyms: [Gym] {
        gyms.sorted { lhs, rhs in
            if lhs.gymId == defaultGymId { return true }
            if rhs.gymId == defaultGymId { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func isDefault(_ gym: Gym) -> Bool { gym.gymId == defaultGymId }

    /// A gym can be deleted unless it's the user's only one.
    public var canDelete: Bool { gyms.count > 1 }

    public func load() async {
        if gyms.isEmpty { state = .loading }
        do {
            let response = try await api.fetchGyms()
            gyms = response.gyms
            defaultGymId = response.defaultGymId
            state = .loaded
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return }
            if gyms.isEmpty { state = .failed(userMessage(for: error)) } else { actionError = userMessage(for: error) }
        }
    }

    /// Creates a gym. The first gym also becomes the default. Returns true on success.
    public func add(name: String, equipment: Set<EquipmentType>) async -> Bool {
        await perform("Couldn't add the gym.") {
            let gym = try await self.api.createGym(CreateGymRequest(name: Self.clean(name), equipmentTypes: Self.ordered(equipment)))
            self.gyms.append(gym)
            if self.defaultGymId == nil { try await self.setDefault(gym.gymId) }
        }
    }

    /// Saves a new name and equipment for a gym. Returns true on success.
    public func update(_ gym: Gym, name: String, equipment: Set<EquipmentType>) async -> Bool {
        await perform("Couldn't save the gym.") {
            let updated = try await self.api.updateGym(
                id: gym.gymId,
                UpdateGymRequest(name: Self.clean(name), equipmentTypes: Self.ordered(equipment))
            )
            if let index = self.gyms.firstIndex(where: { $0.gymId == gym.gymId }) { self.gyms[index] = updated }
        }
    }

    /// Deletes a gym (never the last one). Deleting the default makes another gym the default.
    public func delete(_ gym: Gym) async -> Bool {
        guard canDelete else { return false }
        return await perform("Couldn't delete the gym.") {
            try await self.api.deleteGym(id: gym.gymId)
            self.gyms.removeAll { $0.gymId == gym.gymId }
            if self.defaultGymId == gym.gymId {
                // The server cleared the default; pick the next gym so the builder still has one.
                self.defaultGymId = nil
                if let next = self.sortedGyms.first { try await self.setDefault(next.gymId) }
            }
        }
    }

    public func makeDefault(_ gym: Gym) async {
        guard !isDefault(gym) else { return }
        _ = await perform("Couldn't change your default gym.") { try await self.setDefault(gym.gymId) }
    }

    private func setDefault(_ gymId: String) async throws {
        let profile = try await api.updateProfile(UserProfileUpdate(defaultGymId: gymId))
        defaultGymId = profile.defaultGymId ?? gymId
        onProfileChanged(profile)
    }

    private func perform(_ failure: String, _ work: @escaping () async throws -> Void) async -> Bool {
        actionError = nil
        do {
            try await work()
            return true
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return false }
            actionError = "\(failure) \(userMessage(for: error))"
            return false
        }
    }

    static func clean(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The catalog's canonical order, regardless of tap order (same as onboarding).
    static func ordered(_ equipment: Set<EquipmentType>) -> [String] {
        EquipmentType.allCases.filter(equipment.contains).map(\.rawValue)
    }
}

/// The add / edit gym form: a name and the equipment the gym has, with the onboarding presets.
@MainActor
@Observable
public final class GymEditorModel {
    public static let maxNameLength = 40

    /// nil when adding a new gym.
    public let gym: Gym?
    public var name: String
    public var selected: Set<EquipmentType>
    public private(set) var isSaving = false

    public init(gym: Gym? = nil) {
        self.gym = gym
        name = gym?.name ?? ""
        // Equipment IDs the app doesn't know (e.g. added on the web later) are dropped on save.
        selected = gym.map { Set($0.equipmentTypes.compactMap(EquipmentType.init(rawValue:))) } ?? Set(EquipmentType.allCases)
    }

    public var isNew: Bool { gym == nil }
    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var canSave: Bool {
        !trimmedName.isEmpty && trimmedName.count <= Self.maxNameLength && !selected.isEmpty && !isSaving
    }

    /// True when editing and nothing changed.
    public var isUnchanged: Bool {
        guard let gym else { return false }
        return trimmedName == gym.name && GymsModel.ordered(selected) == GymsModel.ordered(Set(gym.equipmentTypes.compactMap(EquipmentType.init(rawValue:))))
    }

    public func toggle(_ type: EquipmentType) {
        if selected.contains(type) { selected.remove(type) } else { selected.insert(type) }
    }

    public func apply(_ preset: EquipmentType.Preset) { selected = Set(preset.equipment) }
    public func isPresetActive(_ preset: EquipmentType.Preset) -> Bool { selected == Set(preset.equipment) }

    /// Saves through `gyms` (add or update). Returns true when the sheet can close.
    public func save(using gyms: GymsModel) async -> Bool {
        guard canSave else { return false }
        if isUnchanged { return true }
        isSaving = true
        defer { isSaving = false }
        if let gym {
            return await gyms.update(gym, name: trimmedName, equipment: selected)
        }
        return await gyms.add(name: trimmedName, equipment: selected)
    }
}

extension EquipmentType {
    /// "Dumbbells, Cables +2" style summary for a gym row.
    public static func summary(_ rawValues: [String]) -> String {
        let known = EquipmentType.allCases.filter { rawValues.contains($0.rawValue) }
        if known.count == EquipmentType.allCases.count { return "All equipment" }
        if known.isEmpty { return "No equipment" }
        let shown = known.prefix(2).map(\.label).joined(separator: ", ")
        return known.count > 2 ? "\(shown) +\(known.count - 2)" : shown
    }
}
