import SwiftUI
import HazeEngine

/// User-selectable policy for whether the menu bar icon is shown.
/// Stored in UserDefaults under `haze.menuBarIconMode` (raw value).
public enum MenuBarIconMode: String, CaseIterable, Identifiable {
    /// Show the icon only while an external (non built-in) display is connected.
    case auto = "auto"
    /// Always show the icon, even without an external display.
    case always = "always"
    /// Never show the icon.
    case hidden = "hidden"

    public var id: String { rawValue }
}

/// Whether the menu bar extra should currently be shown.
/// Shared singleton so the SwiftUI App scene (`MenuBarExtra(isInserted:)`) and
/// HazeViewModel (which knows the connected displays) can talk without plumbing.
public final class MenuBarVisibility: ObservableObject {
    public static let shared = MenuBarVisibility()

    private var _isInserted: Bool = true

    /// MenuBarExtra(isInserted:) writes this binding back during view updates.
    /// Publishing unconditionally (like @Published does) re-entered SwiftUI's
    /// AttributeGraph update and pinned the main thread at 100% CPU, so only
    /// notify when the value actually changes.
    public var isInserted: Bool {
        get { _isInserted }
        set {
            guard _isInserted != newValue else { return }
            _isInserted = newValue
            objectWillChange.send()
        }
    }

    private init() {}

    /// Pure rule, exposed for tests: resolve the mode + connected displays into
    /// whether the menu bar icon should be inserted.
    public static func shouldShow(mode: MenuBarIconMode, displays: [DisplayInfo]) -> Bool {
        switch mode {
        case .auto:
            return displays.contains { !$0.isBuiltIn }
        case .always:
            return true
        case .hidden:
            return false
        }
    }

    /// Legacy boolean rule kept for source compatibility with older call sites
    /// and tests: "only with external display" off means always show.
    public static func shouldShow(showOnlyWithExternal: Bool, displays: [DisplayInfo]) -> Bool {
        shouldShow(mode: showOnlyWithExternal ? .auto : .always, displays: displays)
    }
}
