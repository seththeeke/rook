import Foundation
import Observation
import RookModels
import RookNetworking

/// The user's permission to send their data to the AI provider (Amazon Bedrock), shared by the AI builder
/// screen and Settings. Without it the AI builder is unavailable (App Review Guideline 5.1.2(i)).
@MainActor
@Observable
public final class AIConsentModel {
    public private(set) var consent: AIConsent
    public private(set) var isSaving = false
    public private(set) var errorMessage: String?

    private let api: RookAPI
    private let onProfileChanged: @MainActor (UserProfile) -> Void
    private let onSessionExpired: @MainActor () async -> Void

    public init(
        profile: UserProfile,
        api: RookAPI,
        onProfileChanged: @escaping @MainActor (UserProfile) -> Void,
        onSessionExpired: @escaping @MainActor () async -> Void
    ) {
        self.consent = profile.aiConsent
        self.api = api
        self.onProfileChanged = onProfileChanged
        self.onSessionExpired = onSessionExpired
    }

    public var isGranted: Bool { consent == .granted }

    /// Saves the choice on the server. Returns true when it was saved.
    @discardableResult
    public func set(_ granted: Bool) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let updated = try await api.updateProfile(UserProfileUpdate(aiDataConsent: granted))
            consent = updated.aiConsent
            onProfileChanged(updated)
            return true
        } catch {
            if isSessionExpired(error) { await onSessionExpired(); return false }
            errorMessage = "Couldn't save your choice. \(userMessage(for: error))"
            return false
        }
    }
}
