import SwiftUI
import AppKit
import HazeEngine
import HazeUI

@main
struct HazeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var menuBarVisibility = MenuBarVisibility.shared

    var body: some Scene {
        MenuBarExtra(isInserted: $menuBarVisibility.isInserted) {
            MenuBarView(viewModel: appDelegate.viewModel)
        } label: {
            Image(systemName: "circle.lefthalf.filled")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(settings: appDelegate.viewModel.settings,
                         displays: appDelegate.viewModel.displays)
                .frame(minWidth: 450, minHeight: 350)
        }
    }
}

/// Owns the engine lifecycle. SwiftUI's `App` value type is recreated frequently,
/// so the long-lived view model and start/stop logic live in the app delegate.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let viewModel = HazeViewModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar agent: never show a Dock icon even if launched as a bare binary.
        NSApp.setActivationPolicy(.accessory)

        // Fork note: do NOT auto-request Accessibility here.
        // FocusTracker now polls the cursor (4 Hz) so focus tracking works without any
        // TCC permission, and re-prompting on every ad-hoc rebuild (new cdhash => the
        // old grant no longer matches) is noisy. Grant Accessibility manually in
        // System Settings only if you want the AX frontmost-window fallback.
        NSLog("HazeDebug: launch trusted=%@", AccessibilityPermission.isTrusted ? "true" : "false")

        viewModel.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel.stop()
    }
}
