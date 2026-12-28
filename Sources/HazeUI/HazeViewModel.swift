import SwiftUI
import Combine
import Carbon.HIToolbox
import HazeEngine

/// Resolves dim decisions from `HazeSettings`, honoring per-display overrides,
/// the "dim built-in" preference, and the global inactivity ("dim all") mode.
struct HazeSettingsDimPolicy: DimPolicy {
    let settings: HazeSettings
    /// When true, every connected display is dimmed regardless of focus.
    let dimEverything: Bool

    func opacity(for display: DisplayInfo, isActive: Bool) -> CGFloat? {
        // Inactivity mode: dim every eligible display, including the active one.
        if dimEverything {
            return resolvedOpacity(for: display, eligibleWhenActive: true)
        }

        // Normal mode: only inactive displays get dimmed.
        if isActive { return nil }
        return resolvedOpacity(for: display, eligibleWhenActive: false)
    }

    private func resolvedOpacity(for display: DisplayInfo, eligibleWhenActive: Bool) -> CGFloat? {
        // Respect the built-in display preference.
        if display.isBuiltIn && !settings.dimBuiltIn { return nil }
        // Respect per-display enable toggle.
        guard settings.isDisplayEnabled(display.id) else { return nil }

        let level = settings.dimLevelForDisplay(display.id) ?? settings.dimLevel
        // 0 means "not dimmed at all"; 1.0 means a fully black overlay.
        if level <= 0.001 { return nil }
        return CGFloat(min(max(level, 0.0), 1.0))
    }
}

/// Bridges callback-based engine types into SwiftUI's ObservableObject.
public final class HazeViewModel: ObservableObject {
    @Published public var displays: [DisplayInfo] = []
    @Published public var activeDisplayID: CGDirectDisplayID?
    @Published public var isIdleDimming = false

    public let displayMonitor: DisplayMonitor
    public let focusTracker: FocusTracker
    public let dimController: DimController
    public let inactivityMonitor: InactivityMonitor
    public let settings: HazeSettings

    private var hotkey: GlobalHotkey?
    private var cancellables: Set<AnyCancellable> = []
    private var defaultsObserver: NSObjectProtocol?
    private var isRunning = false

    public init(settings: HazeSettings = .shared, displayProvider: DisplayProviding? = nil) {
        self.settings = settings

        let provider = displayProvider ?? SystemDisplayProvider()
        self.displayMonitor = DisplayMonitor(provider: provider)
        self.focusTracker = FocusTracker(
            displayProvider: provider,
            dimmingDelay: settings.delay
        )
        self.dimController = DimController(
            displayProvider: provider,
            opacity: CGFloat(settings.dimLevel),
            animationDuration: settings.fadeDuration
        )
        self.inactivityMonitor = InactivityMonitor(
            timeout: settings.inactivityTimeout * 60
        )

        self.displays = displayMonitor.displays

        wireCallbacks()
        observeSettings()
        updateMenuBarVisibility()
    }

    // MARK: - Lifecycle

    public func start() {
        guard !isRunning else { return }
        isRunning = true

        displayMonitor.start()
        focusTracker.start()
        inactivityMonitor.start()
        registerHotkey()
        syncLoginItem()
        applyDimming()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false

        focusTracker.stop()
        displayMonitor.stop()
        inactivityMonitor.stop()
        hotkey?.unregister()
        hotkey = nil
        dimController.removeAllOverlays()
    }

    // MARK: - Mutations

    public func setEnabled(_ enabled: Bool) {
        settings.isEnabled = enabled
        applyDimming()
    }

    public func setDimLevel(_ level: Double) {
        settings.dimLevel = level
        dimController.opacity = CGFloat(level)
        applyDimming()
    }

    /// Toggle dimming on/off — bound to the global hotkey and the menu switch.
    public func toggleEnabled() {
        setEnabled(!settings.isEnabled)
    }

    // MARK: - Wiring

    private func wireCallbacks() {
        displayMonitor.onDisplaysChanged = { [weak self] in
            guard let self = self else { return }
            self.displays = self.displayMonitor.displays
            self.updateMenuBarVisibility()
            self.applyDimming()
        }

        focusTracker.onActiveDisplayChanged = { [weak self] newID in
            guard let self = self else { return }
            self.activeDisplayID = newID
            self.applyDimming()
        }

        inactivityMonitor.onIdleChanged = { [weak self] idle in
            guard let self = self else { return }
            self.isIdleDimming = idle
            self.applyDimming()
        }
    }

    /// Re-apply settings-derived config to the engine whenever a relevant
    /// preference changes (per-display toggles, dim-built-in, delay, timeout).
    private func observeSettings() {
        // AppStorage-backed properties publish via objectWillChange.
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self = self else { return }
                // Defer so the @AppStorage value is committed before we read it.
                DispatchQueue.main.async {
                    self.applyCurrentSettings()
                }
            }
            .store(in: &cancellables)

        // `@AppStorage` properties on an ObservableObject do not emit objectWillChange
        // when written (e.g. from a SwiftUI Slider/Toggle). UserDefaults.didChangeNotification
        // covers in-process writes so Delay / Fade / Dim built-in take effect immediately.
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.applyCurrentSettings()
        }
    }

    /// Show the menu bar extra according to the user's chosen policy: automatic
    /// (only while an external, non built-in display is connected), always, or hidden.
    func updateMenuBarVisibility() {
        let shouldShow = MenuBarVisibility.shouldShow(
            mode: settings.menuBarIconMode,
            displays: displays
        )
        if MenuBarVisibility.shared.isInserted != shouldShow {
            MenuBarVisibility.shared.isInserted = shouldShow
        }
    }

    /// Push latest settings into the engine + re-apply dimming.
    private func applyCurrentSettings() {
        // Keep the menu bar icon policy in sync even before `start()` runs.
        updateMenuBarVisibility()
        guard isRunning else { return }
        focusTracker.dimmingDelay = settings.delay
        inactivityMonitor.timeout = settings.inactivityTimeout * 60
        dimController.animationDuration = settings.fadeDuration
        syncLoginItem()
        updateMenuBarVisibility()
        applyDimming()
    }

    /// Keep the system login-item registration in sync with the preference,
    /// without thrashing the API on unrelated settings changes.
    private func syncLoginItem() {
        if settings.launchAtLogin != LoginItemManager.isEnabled {
            LoginItemManager.setEnabled(settings.launchAtLogin)
        }
    }

    private func registerHotkey() {
        // Cmd+Shift+D — matches the shortcut advertised in Settings → General.
        hotkey = GlobalHotkey(
            keyCode: UInt32(kVK_ANSI_D),
            modifiers: UInt32(cmdKey | shiftKey)
        ) { [weak self] in
            DispatchQueue.main.async { self?.toggleEnabled() }
        }
    }

    /// Single funnel that pushes the current settings + state into the controller.
    private func applyDimming() {
        guard isRunning else { return }
        dimController.animationDuration = settings.fadeDuration
        if settings.isEnabled {
            dimController.policy = HazeSettingsDimPolicy(
                settings: settings,
                dimEverything: isIdleDimming
            )
            dimController.updateOverlays(activeDisplayID: activeDisplayID)
        } else {
            dimController.removeAllOverlays()
        }
    }

    deinit {
        if let observer = defaultsObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        stop()
    }
}
