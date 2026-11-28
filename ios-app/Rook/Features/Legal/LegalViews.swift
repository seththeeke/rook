import RookFeatures
import RookModels
import SwiftUI

/// Shown after sign-in until the current Terms of Use are accepted (also when the Terms change).
/// Acceptance is recorded on the server with the Terms version and a server timestamp.
struct TermsAcceptanceView: View {
    let appModel: AppModel
    /// The user accepted an earlier version, so this is an update rather than a first agreement.
    let isUpdate: Bool
    @State private var agreed = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Theme.primaryLight)
                            .accessibilityHidden(true)
                        Text(isUpdate ? "We've updated our Terms" : "Before you start")
                            .font(.largeTitle.bold())
                            .foregroundStyle(.white)
                        Text("Please read and agree to Rook's Terms of Use and Privacy Policy to continue.")
                            .foregroundStyle(Theme.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                        point("figure.strengthtraining.traditional", "You train at your own risk",
                              "Exercise can cause injury. Rook isn't responsible for injuries that happen in the gym or anywhere else.")
                        point("sparkles", "Review every AI workout",
                              "Generated workouts are suggestions. Check each exercise, weight and rep count, and only do what fits your own skill and fitness.")
                        point("stethoscope", "Not medical advice",
                              "Talk to a doctor before starting a new program, and stop if something hurts.")
                        point("lock.fill", "Your data stays yours",
                              "We don't sell your data or show ads. You can delete your account any time in Settings.")
                    }
                    .rookCard()

                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Link(destination: LegalDocuments.termsURL) {
                            Label("Read the Terms of Use", systemImage: "doc.text")
                        }
                        Link(destination: LegalDocuments.privacyURL) {
                            Label("Read the Privacy Policy", systemImage: "hand.raised")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .tint(Theme.primaryLight)

                    Toggle(isOn: $agreed) {
                        Text("I have read and agree to the Terms of Use and Privacy Policy, including the assumption of risk and release of liability.")
                            .font(.subheadline)
                            .foregroundStyle(.white)
                    }
                    .tint(Theme.primary)
                    .accessibilityIdentifier("terms.agree")

                    if let error = appModel.termsError {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.danger)
                    }
                }
                .padding(Theme.Spacing.l)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Theme.Spacing.s) {
                    RookButton(title: "Agree and Continue", isLoading: appModel.isAcceptingTerms) {
                        Task { await appModel.acceptTerms() }
                    }
                    .buttonStyle(.rookPrimary)
                    .disabled(!agreed)
                    .accessibilityIdentifier("terms.accept")
                    Button("Sign out") { Task { await appModel.signOut() } }
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .disabled(appModel.isAcceptingTerms)
                }
                .padding(Theme.Spacing.m)
                .background(Theme.background)
            }
        }
        .accessibilityIdentifier("terms.screen")
    }

    private func point(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.primaryLight)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Replaces the AI builder until the user allows AI data sharing: asks the first time, and explains that the
/// feature is unavailable after they've turned it off.
struct AIConsentGateView: View {
    let consent: AIConsentModel
    let onAllowed: () -> Void
    let onBuildManually: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Image(systemName: consent.consent == .withdrawn ? "slash.circle" : "sparkles")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Theme.primaryLight)
                        .accessibilityHidden(true)
                    Text(consent.consent == .withdrawn ? "AI Workout Builder is off" : "Use the AI Workout Builder?")
                        .font(.title2.bold())
                    Text(consent.consent == .withdrawn
                         ? "It's unavailable because you haven't allowed Rook to share your workout data with its AI provider. Turn it back on below or in Settings."
                         : "To build a workout for you, Rook sends some of your data to its AI provider. Here's what's shared:")
                        .foregroundStyle(Theme.textSecondary)
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Text("Sent to Amazon Bedrock (Amazon Web Services) through Rook's servers:")
                        .font(.subheadline.weight(.semibold))
                    bullet("What you type, like \u{201C}45 minute push day\u{201D}")
                    bullet("The equipment at the gym you pick")
                    bullet("Your goals and a summary of recent workouts (exercises, sets, reps and weights)")
                    Text("Never your name, email or password. AWS doesn't use it to train its models.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 2)
                    Link("How Rook uses AI", destination: LegalDocuments.privacyAIURL)
                        .font(.footnote.weight(.semibold))
                        .tint(Theme.primaryLight)
                }
                .rookCard()

                AIReviewNotice()

                if let error = consent.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }
            }
            .padding(Theme.Spacing.m)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Theme.Spacing.s) {
                RookButton(title: "Allow and Continue", isLoading: consent.isSaving) {
                    Task { if await consent.set(true) { onAllowed() } }
                }
                .buttonStyle(.rookPrimary)
                .accessibilityIdentifier("ai.consent.allow")
                Button("Build it myself instead", action: onBuildManually)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .disabled(consent.isSaving)
            }
            .padding(Theme.Spacing.m)
            .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) })
        }
        .background(Theme.background.ignoresSafeArea())
        .accessibilityIdentifier("ai.consent")
    }

    private func bullet(_ text: String) -> some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: "circle.fill").font(.system(size: 5)).foregroundStyle(Theme.primaryLight)
        }
    }
}

/// The reminder that AI output must be checked before it's done (Terms of Use §3).
struct AIReviewNotice: View {
    var body: some View {
        Label {
            Text("AI suggestions can be wrong. Review every exercise, weight and rep count, and only do what fits your experience and health.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
        }
        .accessibilityElement(children: .combine)
    }
}
