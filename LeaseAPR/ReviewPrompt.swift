import Foundation

/// In-app review prompt bookkeeping. ContentView calls Apple's system
/// review request (SwiftUI `requestReview`) once the user has finished
/// their third calculation with a valid result, spread over at least two
/// separate launches, and at most once per app version. Apple also caps
/// the system prompt to 3 times per 365 days per user.
enum ReviewPrompt {
    private static let launchCountKey = "reviewPrompt.launchCount"
    private static let calcCountKey = "reviewPrompt.completedCalculations"
    private static let calcLaunchesKey = "reviewPrompt.launchesWithCalculation"
    private static let lastCalcLaunchKey = "reviewPrompt.lastCalculationLaunch"
    private static let lastVersionKey = "reviewPrompt.lastPromptedVersion"
    private static let triggerAfterCalculations = 3
    private static let minimumLaunches = 2

    private static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// Call once per process launch, from the App's init.
    static func recordLaunch() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: launchCountKey) + 1, forKey: launchCountKey)
    }

    /// Call when the user finishes a calculation and sees a valid result.
    /// Returns true when the review request should be shown.
    static func recordCalculation() -> Bool {
        let defaults = UserDefaults.standard
        let calcs = defaults.integer(forKey: calcCountKey) + 1
        defaults.set(calcs, forKey: calcCountKey)

        let launch = defaults.integer(forKey: launchCountKey)
        if defaults.integer(forKey: lastCalcLaunchKey) != launch {
            defaults.set(launch, forKey: lastCalcLaunchKey)
            defaults.set(defaults.integer(forKey: calcLaunchesKey) + 1, forKey: calcLaunchesKey)
        }

        guard calcs >= triggerAfterCalculations,
              defaults.integer(forKey: calcLaunchesKey) >= minimumLaunches
        else { return false }
        return defaults.string(forKey: lastVersionKey) != currentVersion
    }

    /// Call right after the review request was shown. Resets the counters
    /// so the next version also waits for 3 calculations over 2 launches.
    static func markPrompted() {
        let defaults = UserDefaults.standard
        defaults.set(currentVersion, forKey: lastVersionKey)
        defaults.set(0, forKey: calcCountKey)
        defaults.set(0, forKey: calcLaunchesKey)
        defaults.set(0, forKey: lastCalcLaunchKey)
    }
}
