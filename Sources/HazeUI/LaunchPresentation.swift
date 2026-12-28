import Foundation

/// Pure rules deciding when Haze presents its Settings window, exposed for tests.
public enum LaunchPresentation {
    /// A manual launch (Finder / Launchpad / Spotlight / `open`) shows Settings;
    /// a launch-at-login (SMAppService) stays silent.
    public static func shouldShowSettingsOnOpen(launchedAsLoginItem: Bool) -> Bool {
        !launchedAsLoginItem
    }

    /// Re-opening an already-running app shows Settings unless the event came
    /// from a Shortcuts / Automator workflow (programmatic opens stay silent).
    public static func shouldShowSettingsOnReopen(senderBundleIdentifier: String?) -> Bool {
        guard let id = senderBundleIdentifier?.lowercased() else { return true }
        return !(id.contains("workflow") || id.contains("shortcut"))
    }
}
