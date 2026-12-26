import SwiftUI
import HazeEngine

/// Whether the menu bar extra should currently be shown.
/// Shared singleton so the SwiftUI App scene (`MenuBarExtra(isInserted:)`) and
/// HazeViewModel (which knows the connected displays) can talk without plumbing.
public final class MenuBarVisibility: ObservableObject {
    public static let shared = MenuBarVisibility()

    @Published public var isInserted: Bool = true

    private init() {}

    /// Pure rule, exposed for tests: show the icon unless "only with external display"
    /// is enabled and no external (non built-in) display is connected.
    public static func shouldShow(showOnlyWithExternal: Bool, displays: [DisplayInfo]) -> Bool {
        guard showOnlyWithExternal else { return true }
        return displays.contains { !$0.isBuiltIn }
    }
}
