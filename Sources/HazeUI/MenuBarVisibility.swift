import SwiftUI
import HazeEngine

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

    /// Pure rule, exposed for tests: show the icon unless "only with external display"
    /// is enabled and no external (non built-in) display is connected.
    public static func shouldShow(showOnlyWithExternal: Bool, displays: [DisplayInfo]) -> Bool {
        guard showOnlyWithExternal else { return true }
        return displays.contains { !$0.isBuiltIn }
    }
}
