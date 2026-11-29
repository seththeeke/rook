import Foundation
import Testing
import RookModels
import RookNetworking
@testable import RookFeatures

@MainActor
@Suite("Gyms")
struct GymsModelTests {
    let api = FakeAPI()
    let changed = Locked<[String?]>([])
    let expired = Locked(0)

    func makeModel() -> GymsModel {
        GymsModel(api: api, onProfileChanged: { [changed] profile in changed.mutate { $0.append(profile.defaultGymId) } }) { [expired] in
            expired.mutate { $0 += 1 }
        }
    }

    func seed() {
        api.gyms = GymsListResponse(gyms: [
            Gym(gymId: "home", name: "Home", equipmentTypes: ["dumbbells"]),
            Gym(gymId: "iron", name: "Iron Works", equipmentTypes: EquipmentType.allCases.map(\.rawValue)),
        ], defaultGymId: "iron")
        api.profile.defaultGymId = "iron"
    }

    @Test func loadsWithTheDefaultFirst() async {
        seed()
        let model = makeModel()
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.sortedGyms.map(\.gymId) == ["iron", "home"])
        #expect(model.isDefault(model.sortedGyms[0]))
        #expect(model.canDelete)
    }

    @Test func addingTheFirstGymMakesItTheDefault() async {
        let model = makeModel()
        await model.load()
        #expect(await model.add(name: "  Garage  ", equipment: [.weightRack, .dumbbells]))
        #expect(api.createdGyms.get().first == CreateGymRequest(name: "Garage", equipmentTypes: ["dumbbells", "weight_rack"]))
        #expect(model.defaultGymId == "gym-new")
        #expect(changed.get() == ["gym-new"])
    }

    @Test func addingAnotherGymKeepsTheDefault() async {
        seed()
        let model = makeModel()
        await model.load()
        #expect(await model.add(name: "Hotel", equipment: [.cardio]))
        #expect(model.gyms.count == 3)
        #expect(model.defaultGymId == "iron")
        #expect(api.updates.get().isEmpty)
    }

    @Test func updatesNameAndEquipment() async {
        seed()
        let model = makeModel()
        await model.load()
        let home = model.gyms.first { $0.gymId == "home" }!
        #expect(await model.update(home, name: "Home Gym", equipment: [.dumbbells, .cardio]))
        #expect(model.gyms.first { $0.gymId == "home" }?.name == "Home Gym")
        #expect(model.gyms.first { $0.gymId == "home" }?.equipmentTypes == ["dumbbells", "cardio"])
    }

    @Test func deletingTheDefaultPromotesAnotherGym() async {
        seed()
        let model = makeModel()
        await model.load()
        let iron = model.gyms.first { $0.gymId == "iron" }!
        #expect(await model.delete(iron))
        #expect(model.gyms.map(\.gymId) == ["home"])
        #expect(model.defaultGymId == "home")
        #expect(api.updates.get().last?.defaultGymId == "home")
    }

    @Test func theLastGymCantBeDeleted() async {
        api.gyms = GymsListResponse(gyms: [Gym(gymId: "only", name: "Only", equipmentTypes: [])], defaultGymId: "only")
        let model = makeModel()
        await model.load()
        #expect(!model.canDelete)
        #expect(await model.delete(model.gyms[0]) == false)
        #expect(!api.calls.get().contains { $0.hasPrefix("deleteGym") })
    }

    @Test func makeDefaultUpdatesTheProfile() async {
        seed()
        let model = makeModel()
        await model.load()
        await model.makeDefault(model.gyms.first { $0.gymId == "home" }!)
        #expect(model.defaultGymId == "home")
        #expect(changed.get() == ["home"])
    }

    @Test func failuresShowAMessageAndKeepState() async {
        seed()
        let model = makeModel()
        await model.load()
        api.fail(.updateGym, with: APIError.network(.notConnectedToInternet))
        let home = model.gyms.first { $0.gymId == "home" }!
        #expect(await model.update(home, name: "New", equipment: [.cardio]) == false)
        #expect(model.actionError?.hasPrefix("Couldn't save the gym.") == true)
        #expect(model.gyms.first { $0.gymId == "home" }?.name == "Home")
    }

    @Test func loadFailureIsRetryable() async {
        api.fail(.gyms, with: APIError.network(.timedOut))
        let model = makeModel()
        await model.load()
        guard case .failed = model.state else { Issue.record("expected failed"); return }
    }

    @Test func expiredSessionSignsOut() async {
        api.fail(.gyms, with: APIError.unauthorized)
        let model = makeModel()
        await model.load()
        #expect(expired.get() == 1)
    }

    @Test func editorValidatesAndDetectsNoChanges() {
        let gym = Gym(gymId: "home", name: "Home", equipmentTypes: ["dumbbells", "mystery"])
        let editor = GymEditorModel(gym: gym)
        #expect(editor.selected == [.dumbbells]) // unknown IDs are dropped
        #expect(editor.isUnchanged)
        editor.name = "   "
        #expect(!editor.canSave)
        editor.name = String(repeating: "x", count: GymEditorModel.maxNameLength + 1)
        #expect(!editor.canSave)
        editor.name = "Home"
        editor.selected = []
        #expect(!editor.canSave)
        editor.apply(.home)
        #expect(editor.isPresetActive(.home))
        #expect(editor.canSave)

        let fresh = GymEditorModel()
        #expect(fresh.isNew)
        #expect(fresh.selected == Set(EquipmentType.allCases))
        #expect(!fresh.canSave) // needs a name
    }

    @Test func editorSavesThroughTheGymsModel() async {
        seed()
        let model = makeModel()
        await model.load()
        let editor = GymEditorModel()
        editor.name = "Travel"
        editor.apply(.minimalist)
        #expect(await editor.save(using: model))
        #expect(api.createdGyms.get().last == CreateGymRequest(name: "Travel", equipmentTypes: ["dumbbells"]))
    }

    @Test func equipmentSummary() {
        #expect(EquipmentType.summary(EquipmentType.allCases.map(\.rawValue)) == "All equipment")
        #expect(EquipmentType.summary(["dumbbells"]) == "Dumbbells")
        #expect(EquipmentType.summary(["cardio", "dumbbells", "cables", "machines"]) == "Dumbbells, Cables +2")
        #expect(EquipmentType.summary([]) == "No equipment")
    }
}
