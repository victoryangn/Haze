import XCTest
@testable import HazeUI
@testable import HazeEngine

final class HazeUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        // Clear persisted settings between tests
        let keys = ["haze.enabled", "haze.dimLevel", "haze.delay", "haze.dimBuiltIn",
                     "haze.launchAtLogin", "haze.inactivityTimeout",
                     "haze.displayEnabled", "haze.displayDimLevel"]
        for key in keys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    // MARK: - Test ID 7: popover_dim_slider_live_preview

    func test_popover_dim_slider_live_preview() {
        let settings = HazeSettings()

        // Default dim level
        XCTAssertEqual(settings.dimLevel, 0.5, accuracy: 0.01, "Default dim level should be 0.5")

        // Simulate slider change
        settings.dimLevel = 0.7
        XCTAssertEqual(settings.dimLevel, 0.7, accuracy: 0.01, "Dim level should update to 0.7")

        // Verify bounds
        settings.dimLevel = 0.1
        XCTAssertEqual(settings.dimLevel, 0.1, accuracy: 0.01, "Dim level should accept minimum 0.1")

        settings.dimLevel = 0.9
        XCTAssertEqual(settings.dimLevel, 0.9, accuracy: 0.01, "Dim level should accept maximum 0.9")
    }

    func test_dim_slider_updates_controller() {
        let provider = MockDisplayProvider()
        let viewModel = HazeViewModel(settings: HazeSettings(), displayProvider: provider)

        viewModel.setDimLevel(0.6)
        XCTAssertEqual(viewModel.settings.dimLevel, 0.6, accuracy: 0.01)
        XCTAssertEqual(Double(viewModel.dimController.opacity), 0.6, accuracy: 0.01)
    }

    // MARK: - Test ID 8: per_display_toggle

    func test_per_display_toggle() {
        let settings = HazeSettings()
        let testDisplayID: UInt32 = 12345

        // Display should be enabled by default
        XCTAssertTrue(settings.isDisplayEnabled(testDisplayID), "Display should be enabled by default")

        // Disable display
        settings.setDisplayEnabled(testDisplayID, enabled: false)
        XCTAssertFalse(settings.isDisplayEnabled(testDisplayID), "Display should be disabled after toggle")

        // Re-enable display
        settings.setDisplayEnabled(testDisplayID, enabled: true)
        XCTAssertTrue(settings.isDisplayEnabled(testDisplayID), "Display should be re-enabled after toggle")
    }

    func test_per_display_custom_dim_level() {
        let settings = HazeSettings()
        let testDisplayID: UInt32 = 12345

        // No custom level by default
        XCTAssertNil(settings.dimLevelForDisplay(testDisplayID), "No custom dim level by default")

        // Set custom level
        settings.setDimLevel(testDisplayID, level: 0.6)
        XCTAssertEqual(settings.dimLevelForDisplay(testDisplayID) ?? 0, 0.6, accuracy: 0.01)
    }

    // MARK: - Test ID 9: global_hotkey_toggle

    func test_global_hotkey_toggle() {
        let provider = MockDisplayProvider()
        let viewModel = HazeViewModel(settings: HazeSettings(), displayProvider: provider)

        // Default state is disabled
        XCTAssertFalse(viewModel.settings.isEnabled, "Dimming should be off by default")

        // Toggle on
        viewModel.setEnabled(true)
        XCTAssertTrue(viewModel.settings.isEnabled, "Dimming should be on after toggle")

        // Toggle off
        viewModel.setEnabled(false)
        XCTAssertFalse(viewModel.settings.isEnabled, "Dimming should be off after second toggle")
    }

    // MARK: - Settings Persistence

    func test_settings_defaults() {
        let settings = HazeSettings()

        XCTAssertFalse(settings.isEnabled)
        XCTAssertEqual(settings.dimLevel, 0.5, accuracy: 0.01)
        XCTAssertEqual(settings.delay, 0.0, accuracy: 0.01)
        XCTAssertFalse(settings.dimBuiltIn)
        XCTAssertFalse(settings.launchAtLogin)
        XCTAssertEqual(settings.inactivityTimeout, 0.0, accuracy: 0.01)
    }

    // MARK: - Settings-derived Dim Policy

    private let builtIn = DisplayInfo(id: 1, frame: .zero, name: "Built-in", isBuiltIn: true)
    private let external = DisplayInfo(id: 2, frame: .zero, name: "External", isBuiltIn: false)

    func test_policy_skipsBuiltInByDefault() {
        let settings = HazeSettings()
        let policy = HazeSettingsDimPolicy(settings: settings, dimEverything: false)
        // Built-in inactive display stays clear by default.
        XCTAssertNil(policy.opacity(for: builtIn, isActive: false))
        // External inactive display gets dimmed.
        XCTAssertEqual(policy.opacity(for: external, isActive: false) ?? 0, 0.5, accuracy: 0.01)
    }

    func test_policy_honorsDimBuiltIn() {
        let settings = HazeSettings()
        settings.dimBuiltIn = true
        let policy = HazeSettingsDimPolicy(settings: settings, dimEverything: false)
        XCTAssertNotNil(policy.opacity(for: builtIn, isActive: false))
    }

    func test_policy_honorsPerDisplayDisable() {
        let settings = HazeSettings()
        settings.setDisplayEnabled(external.id, enabled: false)
        let policy = HazeSettingsDimPolicy(settings: settings, dimEverything: false)
        XCTAssertNil(policy.opacity(for: external, isActive: false),
                     "A disabled display must never be dimmed")
    }

    func test_policy_honorsPerDisplayLevel() {
        let settings = HazeSettings()
        settings.setDimLevel(external.id, level: 0.85)
        let policy = HazeSettingsDimPolicy(settings: settings, dimEverything: false)
        XCTAssertEqual(policy.opacity(for: external, isActive: false) ?? 0, 0.85, accuracy: 0.01)
    }

    func test_menuBarVisibility_shouldShow() {
        let builtIn = DisplayInfo(id: 1, frame: .zero, name: "Built-in", isBuiltIn: true)
        let external = DisplayInfo(id: 2, frame: .zero, name: "External", isBuiltIn: false)

        // Setting off -> always show, even with only the built-in display.
        XCTAssertTrue(MenuBarVisibility.shouldShow(showOnlyWithExternal: false, displays: [builtIn]))
        // Setting on -> hide when no external display is connected.
        XCTAssertFalse(MenuBarVisibility.shouldShow(showOnlyWithExternal: true, displays: [builtIn]))
        // Setting on -> show again as soon as an external display is present.
        XCTAssertTrue(MenuBarVisibility.shouldShow(showOnlyWithExternal: true, displays: [builtIn, external]))
    }

    func test_menuBarVisibility_followsDisplays() {
        let settings = HazeSettings()
        settings.showOnlyWithExternal = true
        let provider = MockDisplayProvider()
        provider.displays = [DisplayInfo(id: 1, frame: .zero, name: "Main", isBuiltIn: true)]
        let viewModel = HazeViewModel(settings: settings, displayProvider: provider)
        XCTAssertFalse(MenuBarVisibility.shared.isInserted, "Hidden while only the built-in display is connected")

        provider.displays = [
            DisplayInfo(id: 1, frame: .zero, name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: .zero, name: "External", isBuiltIn: false)
        ]
        viewModel.displayMonitor.refresh()
        XCTAssertTrue(MenuBarVisibility.shared.isInserted, "Shown once an external display is connected")

        settings.showOnlyWithExternal = false
        viewModel.updateMenuBarVisibility()
        XCTAssertTrue(MenuBarVisibility.shared.isInserted)
    }

    func test_policy_allows_full_black_and_zero() {
        let settings = HazeSettings()
        settings.dimBuiltIn = true
        let policy = HazeSettingsDimPolicy(settings: settings, dimEverything: false)

        settings.dimLevel = 1.0
        XCTAssertEqual(policy.opacity(for: external, isActive: false) ?? -1, 1.0, accuracy: 0.01,
                       "Preset Black should produce a fully opaque (black) overlay")

        settings.dimLevel = 0.0
        XCTAssertNil(policy.opacity(for: external, isActive: false),
                     "Dim level 0 (preset Bright) should not create an overlay")
    }

    func test_dimPreset_nearest() {
        XCTAssertEqual(DimPreset.nearest(to: 1.0), 1.0)
        XCTAssertEqual(DimPreset.nearest(to: 0.9), 1.0)
        XCTAssertEqual(DimPreset.nearest(to: 0.5), 0.5)
        XCTAssertEqual(DimPreset.nearest(to: 0.05), 0.0)
    }

    func test_policy_dimEverythingDimsActive() {
        let settings = HazeSettings()
        settings.dimBuiltIn = true
        let policy = HazeSettingsDimPolicy(settings: settings, dimEverything: true)
        // Even the active display is dimmed in inactivity mode.
        XCTAssertNotNil(policy.opacity(for: external, isActive: true))
        XCTAssertNotNil(policy.opacity(for: builtIn, isActive: true))
    }

    func test_inactivityMonitor_seededFromMinutes() {
        let settings = HazeSettings()
        settings.inactivityTimeout = 5 // minutes
        let provider = MockDisplayProvider()
        let viewModel = HazeViewModel(settings: settings, displayProvider: provider)
        XCTAssertEqual(viewModel.inactivityMonitor.timeout, 300, accuracy: 0.01,
                       "Inactivity timeout should convert minutes to seconds")
    }
}

// MARK: - Test Helpers

final class MockDisplayProvider: DisplayProviding {
    var displays: [DisplayInfo] = [
        DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
        DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 1920, height: 1080), name: "External", isBuiltIn: false)
    ]

    func connectedDisplays() -> [DisplayInfo] { displays }

    func displayContaining(point: CGPoint) -> CGDirectDisplayID? {
        displays.first { $0.frame.contains(point) }?.id
    }

    func startObservingReconfiguration(handler: @escaping () -> Void) {}
    func stopObservingReconfiguration() {}
}
