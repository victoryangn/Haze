import SwiftUI
import AppKit
import Carbon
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
    }
}

/// Owns the engine lifecycle. SwiftUI's `App` value type is recreated frequently,
/// so the long-lived view model and start/stop logic live in the app delegate.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let viewModel = HazeViewModel()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // A user launch from Finder / Launchpad / Spotlight / `open` delivers an "open
        // application" Apple Event, while a launch-at-login (SMAppService) does not.
        // On a manual launch always show the Settings window (whatever the menu bar
        // icon mode), so the app never appears "dead"; login launches stay silent.
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleOpenApplicationEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kCoreEventClass),
            andEventID: AEEventID(kAEOpenApplication)
        )
    }

    @objc private func handleOpenApplicationEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        // macOS sends every launch an "open application" Apple event. A launch-at-login
        // launch is flagged with keyAEPropData == keyAELaunchedAsLogInItem (AERegistry.h);
        // in that case stay silent (no Settings window) even if the menu bar icon is hidden
        // because no external display is connected.
        let launchedAsLoginItem = event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        NSLog("HazeDebug: openApplication AppleEvent iconInserted=%d loginItem=%d", MenuBarVisibility.shared.isInserted ? 1 : 0, launchedAsLoginItem ? 1 : 0)
        // Any manual launch (Finder / Launchpad / Spotlight / `open`) shows Settings,
        // regardless of the menu bar icon mode or whether an external display is connected;
        // a login-item launch stays silent.
        if LaunchPresentation.shouldShowSettingsOnOpen(launchedAsLoginItem: launchedAsLoginItem) {
            showSettingsWindow()
        }
    }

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

    /// Same behaviour as MonitorControl: opening the app again (Finder / Spotlight /
    /// `open -a Haze`) always shows the Settings window - essential when the menu bar
    /// icon is hidden because no external display is connected (Haze is LSUIElement,
    /// so without this nothing at all would appear). Programmatic opens from
    /// Shortcuts / Automator workflows are ignored.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSLog("HazeDebug: applicationShouldHandleReopen hasVisibleWindows=%d iconInserted=%d", flag ? 1 : 0, MenuBarVisibility.shared.isInserted ? 1 : 0)
        if LaunchPresentation.shouldShowSettingsOnReopen(senderBundleIdentifier: currentReopenSenderBundleIdentifier()) {
            showSettingsWindow()
        }
        return false
    }

    private func currentReopenSenderBundleIdentifier() -> String? {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return nil }
        if let pid = event.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value,
           let sender = NSRunningApplication(processIdentifier: pid_t(pid)) {
            return sender.bundleIdentifier
        }
        if let pid = event.attributeDescriptor(forKeyword: keyAddressAttr)?.coerce(toDescriptorType: typeKernelProcessID)?.int32Value,
           let sender = NSRunningApplication(processIdentifier: pid_t(pid)) {
            return sender.bundleIdentifier
        }
        return nil
    }

    private var settingsWindow: NSWindow?
    private var settingsHosting: NSHostingController<AnyView>?

    /// Own NSWindow (like MonitorControl's SettingsWindowController). SwiftUI's
    /// `Settings` scene + showSettingsWindow: did not actually present a window for
    /// this LSUIElement app on macOS 13.7, so host SettingsView ourselves.
    private func showSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        let content = AnyView(
            SettingsView(settings: viewModel.settings, displays: viewModel.displays)
                .frame(minWidth: 450, minHeight: 520)
        )
        if let window = settingsWindow, let hosting = settingsHosting {
            hosting.rootView = content
            window.makeKeyAndOrderFront(nil)
            return
        }
        let hosting = NSHostingController(rootView: content)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Haze"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        settingsWindow = window
        settingsHosting = hosting
    }
}
