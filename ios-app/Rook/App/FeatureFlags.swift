/// Compile-time feature switches. Flip a value and rebuild to ship a build with or without a feature;
/// the code behind a disabled flag is still compiled, just never reachable from the UI.
enum FeatureFlags {
    /// Workout plans (specs/workout-plan.md): "Plan a schedule" on New Workout and the Profile
    /// "Workout Plans" card. The backend endpoints exist either way.
    static let workoutPlans = true
}
