import XCTest
@testable import HazeEngine
import CoreGraphics

// MARK: - Test Doubles

final class MockDisplayProvider: DisplayProviding {
    var displays: [DisplayInfo] = []
    var onReconfiguration: (() -> Void)?

    func connectedDisplays() -> [DisplayInfo] {
        displays
    }

    func displayContaining(point: CGPoint) -> CGDirectDisplayID? {
        for display in displays {
            if display.frame.contains(point) {
                return display.id
            }
        }
        return nil
    }

    func startObservingReconfiguration(handler: @escaping () -> Void) {
        onReconfiguration = handler
    }

    func stopObservingReconfiguration() {
        onReconfiguration = nil
    }
}

final class MockCursorProvider: CursorProviding {
    var position: CGPoint = .zero
}

final class MockFrontmostWindowProvider: FrontmostWindowProviding {
    var windowFrame: CGRect? = nil
    var onChange: (() -> Void)?

    func frontmostWindowFrame() -> CGRect? {
        windowFrame
    }

    func startObserving(handler: @escaping () -> Void) {
        onChange = handler
    }

    func stopObserving() {
        onChange = nil
    }
}

final class MockOverlayWindow: OverlayWindowProtocol {
    let targetDisplayID: CGDirectDisplayID
    var currentOpacity: CGFloat = 0
    var frame: CGRect
    var isClickThrough: Bool = true
    var isVisible: Bool = false
    var animationDuration: TimeInterval = 0
    private(set) var fadeInCalled = false
    private(set) var fadeOutCalled = false

    init(displayID: CGDirectDisplayID, frame: CGRect) {
        self.targetDisplayID = displayID
        self.frame = frame
    }

    func fadeIn(to opacity: CGFloat, duration: TimeInterval) {
        fadeInCalled = true
        animationDuration = duration
        currentOpacity = opacity
        isVisible = true
    }

    func fadeOut(duration: TimeInterval) {
        fadeOutCalled = true
        animationDuration = duration
        currentOpacity = 0
        isVisible = false
    }

    func close() {
        isVisible = false
        currentOpacity = 0
    }
}

final class MockOverlayFactory: OverlayWindowFactory {
    var createdWindows: [CGDirectDisplayID: MockOverlayWindow] = [:]

    func makeOverlay(for displayID: CGDirectDisplayID, frame: CGRect) -> OverlayWindowProtocol {
        let window = MockOverlayWindow(displayID: displayID, frame: frame)
        createdWindows[displayID] = window
        return window
    }
}

// MARK: - Test 1: Focus Tracks Cursor Position

final class FocusTracksCursorPositionTests: XCTestCase {
    func test_activeDisplayFollowsCursor() {
        let displayProvider = MockDisplayProvider()
        displayProvider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false),
        ]

        let cursorProvider = MockCursorProvider()
        cursorProvider.position = CGPoint(x: 100, y: 100)

        let windowProvider = MockFrontmostWindowProvider()
        let tracker = FocusTracker(
            displayProvider: displayProvider,
            cursorProvider: cursorProvider,
            frontmostWindowProvider: windowProvider,
            dimmingDelay: 0
        )

        tracker.updateFocus()
        XCTAssertEqual(tracker.activeDisplayID, 1)

        cursorProvider.position = CGPoint(x: 2000, y: 500)
        tracker.updateFocus()
        XCTAssertEqual(tracker.activeDisplayID, 2)
    }
}

// MARK: - Test 2: Focus Tracks Frontmost Window

final class FocusTracksFrontmostWindowTests: XCTestCase {
    func test_activeDisplayFollowsFrontmostWindow() {
        let displayProvider = MockDisplayProvider()
        displayProvider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false),
        ]

        // Cursor is NOT on any display (off-screen)
        let cursorProvider = MockCursorProvider()
        cursorProvider.position = CGPoint(x: -100, y: -100)

        let windowProvider = MockFrontmostWindowProvider()
        windowProvider.windowFrame = CGRect(x: 2000, y: 100, width: 800, height: 600)

        let tracker = FocusTracker(
            displayProvider: displayProvider,
            cursorProvider: cursorProvider,
            frontmostWindowProvider: windowProvider,
            dimmingDelay: 0
        )

        tracker.updateFocus()
        // Window center is at (2400, 400) which is on display 2
        XCTAssertEqual(tracker.activeDisplayID, 2)
    }
}

// MARK: - Test 3: Overlay Covers Full Display

final class OverlayCoversFullDisplayTests: XCTestCase {
    func test_overlayMatchesDisplayFrame() {
        let displayProvider = MockDisplayProvider()
        let displayFrame = CGRect(x: 1920, y: 0, width: 2560, height: 1440)
        displayProvider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: displayFrame, name: "External", isBuiltIn: false),
        ]

        let factory = MockOverlayFactory()
        let controller = DimController(
            displayProvider: displayProvider,
            overlayFactory: factory,
            opacity: 0.5,
            animationDuration: 0
        )

        controller.updateOverlays(activeDisplayID: 1)

        let overlay = factory.createdWindows[2]
        XCTAssertNotNil(overlay)
        XCTAssertEqual(overlay?.frame, displayFrame)
    }
}

// MARK: - Test 4: Overlay Ignores Mouse Clicks

final class OverlayIgnoresMouseClicksTests: XCTestCase {
    func test_overlayIsClickThrough() {
        let displayProvider = MockDisplayProvider()
        displayProvider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false),
        ]

        let factory = MockOverlayFactory()
        let controller = DimController(
            displayProvider: displayProvider,
            overlayFactory: factory,
            opacity: 0.5,
            animationDuration: 0
        )

        controller.updateOverlays(activeDisplayID: 1)

        let overlay = factory.createdWindows[2]
        XCTAssertNotNil(overlay)
        XCTAssertTrue(overlay!.isClickThrough)
    }
}

// MARK: - Test 5: Overlay Fade Animation

final class OverlayFadeAnimationTests: XCTestCase {
    func test_fadeDurationIsApplied() {
        let displayProvider = MockDisplayProvider()
        displayProvider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false),
        ]

        let factory = MockOverlayFactory()
        let controller = DimController(
            displayProvider: displayProvider,
            overlayFactory: factory,
            opacity: 0.5,
            animationDuration: 0.2
        )

        controller.updateOverlays(activeDisplayID: 1)

        let overlay = factory.createdWindows[2]
        XCTAssertNotNil(overlay)
        XCTAssertTrue(overlay!.fadeInCalled)
        XCTAssertEqual(overlay!.animationDuration, 0.2, accuracy: 0.01)
        XCTAssertEqual(overlay!.currentOpacity, 0.5, accuracy: 0.01)

        // Switch active to display 2 -> display 2 overlay fades out
        controller.updateOverlays(activeDisplayID: 2)
        XCTAssertTrue(overlay!.fadeOutCalled)
    }
}

// MARK: - Test 6: Display Connect/Disconnect Handling

final class DisplayConnectDisconnectTests: XCTestCase {
    func test_overlaysUpdateOnDisplayChange() {
        let displayProvider = MockDisplayProvider()
        displayProvider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false),
        ]

        let factory = MockOverlayFactory()
        let controller = DimController(
            displayProvider: displayProvider,
            overlayFactory: factory,
            opacity: 0.5,
            animationDuration: 0
        )

        controller.updateOverlays(activeDisplayID: 1)
        XCTAssertNotNil(factory.createdWindows[2])
        XCTAssertNil(factory.createdWindows[1])

        // Third display connects
        displayProvider.displays.append(
            DisplayInfo(id: 3, frame: CGRect(x: 4480, y: 0, width: 1920, height: 1080), name: "Third", isBuiltIn: false)
        )
        controller.updateOverlays(activeDisplayID: 1)
        XCTAssertNotNil(factory.createdWindows[3])

        // Display 2 disconnects
        displayProvider.displays.removeAll { $0.id == 2 }
        controller.updateOverlays(activeDisplayID: 1)
        let overlay2 = factory.createdWindows[2]
        XCTAssertNotNil(overlay2)
        XCTAssertFalse(overlay2!.isVisible)
    }

    func test_displayMonitorDetectsReconfiguration() {
        let provider = MockDisplayProvider()
        provider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Main", isBuiltIn: true),
        ]

        let monitor = DisplayMonitor(provider: provider)
        XCTAssertEqual(monitor.displays.count, 1)

        provider.displays.append(
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false)
        )

        var changeNotified = false
        monitor.onDisplaysChanged = {
            changeNotified = true
        }

        monitor.refresh()
        XCTAssertEqual(monitor.displays.count, 2)
        XCTAssertTrue(changeNotified)
    }
}

// MARK: - Test 7: Custom Dim Policy Drives Per-Display Opacity

/// Policy that dims only non-built-in, inactive displays, at a per-display level.
private struct TestPolicy: DimPolicy {
    var dimBuiltIn = false
    var perDisplayLevel: [CGDirectDisplayID: CGFloat] = [:]
    var defaultLevel: CGFloat = 0.5
    var dimEverything = false

    func opacity(for display: DisplayInfo, isActive: Bool) -> CGFloat? {
        if !dimEverything && isActive { return nil }
        if display.isBuiltIn && !dimBuiltIn { return nil }
        return perDisplayLevel[display.id] ?? defaultLevel
    }
}

final class DimPolicyTests: XCTestCase {
    private func makeController() -> (DimController, MockOverlayFactory, MockDisplayProvider) {
        let provider = MockDisplayProvider()
        provider.displays = [
            DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Built-in", isBuiltIn: true),
            DisplayInfo(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440), name: "External", isBuiltIn: false),
        ]
        let factory = MockOverlayFactory()
        let controller = DimController(displayProvider: provider, overlayFactory: factory, animationDuration: 0)
        return (controller, factory, provider)
    }

    func test_builtInNotDimmedByDefault() {
        let (controller, factory, _) = makeController()
        controller.policy = TestPolicy(dimBuiltIn: false)
        // Active is external; built-in is inactive but should stay clear.
        controller.updateOverlays(activeDisplayID: 2)
        XCTAssertNil(factory.createdWindows[1], "Built-in display must not be dimmed when dimBuiltIn is off")
    }

    func test_builtInDimmedWhenEnabled() {
        let (controller, factory, _) = makeController()
        controller.policy = TestPolicy(dimBuiltIn: true)
        controller.updateOverlays(activeDisplayID: 2)
        XCTAssertNotNil(factory.createdWindows[1])
        XCTAssertTrue(factory.createdWindows[1]!.isVisible)
    }

    func test_perDisplayOpacityApplied() {
        let (controller, factory, _) = makeController()
        controller.policy = TestPolicy(perDisplayLevel: [2: 0.8])
        controller.updateOverlays(activeDisplayID: 1)
        XCTAssertEqual(factory.createdWindows[2]?.currentOpacity ?? 0, 0.8, accuracy: 0.01)
    }

    func test_dimEverythingDimsActiveDisplayToo() {
        let (controller, factory, _) = makeController()
        controller.policy = TestPolicy(dimBuiltIn: true, dimEverything: true)
        controller.updateOverlays(activeDisplayID: 2)
        XCTAssertNotNil(factory.createdWindows[1])
        XCTAssertNotNil(factory.createdWindows[2], "Inactivity mode should dim the active display as well")
    }

    func test_changingPolicyUpdatesOpacityInPlace() {
        let (controller, factory, _) = makeController()
        controller.policy = TestPolicy(defaultLevel: 0.4)
        controller.updateOverlays(activeDisplayID: 1)
        XCTAssertEqual(factory.createdWindows[2]?.currentOpacity ?? 0, 0.4, accuracy: 0.01)

        controller.policy = TestPolicy(defaultLevel: 0.7)
        controller.updateOverlays(activeDisplayID: 1)
        XCTAssertEqual(factory.createdWindows[2]?.currentOpacity ?? 0, 0.7, accuracy: 0.01)
    }
}

// MARK: - Test 8: Inactivity Monitor

final class MockIdleTimeProvider: IdleTimeProviding {
    var secondsSinceLastInput: TimeInterval = 0
}

final class InactivityMonitorTests: XCTestCase {
    func test_firesIdleWhenThresholdCrossed() {
        let idle = MockIdleTimeProvider()
        let monitor = InactivityMonitor(idleProvider: idle, timeout: 60)

        var states: [Bool] = []
        monitor.onIdleChanged = { states.append($0) }

        idle.secondsSinceLastInput = 30
        monitor.tick()
        XCTAssertFalse(monitor.isIdle)
        XCTAssertEqual(states, [])

        idle.secondsSinceLastInput = 65
        monitor.tick()
        XCTAssertTrue(monitor.isIdle)
        XCTAssertEqual(states, [true])

        // Activity resumes
        idle.secondsSinceLastInput = 1
        monitor.tick()
        XCTAssertFalse(monitor.isIdle)
        XCTAssertEqual(states, [true, false])
    }

    func test_zeroTimeoutDisablesMonitoring() {
        let idle = MockIdleTimeProvider()
        let monitor = InactivityMonitor(idleProvider: idle, timeout: 0)
        idle.secondsSinceLastInput = 9999
        monitor.tick()
        XCTAssertFalse(monitor.isIdle, "Timeout of 0 must never trigger idle dimming")
    }

    func test_settingTimeoutToZeroClearsIdleState() {
        let idle = MockIdleTimeProvider()
        let monitor = InactivityMonitor(idleProvider: idle, timeout: 10)
        var lastState: Bool?
        monitor.onIdleChanged = { lastState = $0 }

        idle.secondsSinceLastInput = 20
        monitor.tick()
        XCTAssertTrue(monitor.isIdle)

        monitor.timeout = 0
        XCTAssertFalse(monitor.isIdle)
        XCTAssertEqual(lastState, false)
    }
}

// MARK: - Overlay Coordinate Conversion Tests

final class OverlayCoordinateConversionTests: XCTestCase {
    func test_quartzFrameAbovePrimary_convertsToPositiveAppKitOrigin() {
        // Target Mac layout: primary 1920x1200, external 2560x1440 above-left (Quartz y = -1440)
        let quartz = CGRect(x: -348, y: -1440, width: 2560, height: 1440)
        let appKit = DimOverlayWindow.appKitFrame(fromQuartzFrame: quartz, primaryHeight: 1200)
        XCTAssertEqual(appKit, CGRect(x: -348, y: 1200, width: 2560, height: 1440))
    }

    func test_primaryFrame_isUnchanged() {
        let quartz = CGRect(x: 0, y: 0, width: 1920, height: 1200)
        let appKit = DimOverlayWindow.appKitFrame(fromQuartzFrame: quartz, primaryHeight: 1200)
        XCTAssertEqual(appKit, quartz)
    }

    func test_quartzFrameBelowPrimary_convertsToNegativeAppKitOrigin() {
        let quartz = CGRect(x: 0, y: 1200, width: 2560, height: 1440)
        let appKit = DimOverlayWindow.appKitFrame(fromQuartzFrame: quartz, primaryHeight: 1200)
        XCTAssertEqual(appKit, CGRect(x: 0, y: -1440, width: 2560, height: 1440))
    }
}
