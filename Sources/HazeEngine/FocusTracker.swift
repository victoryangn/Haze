import Foundation
import CoreGraphics
import AppKit
import ApplicationServices

// MARK: - Cursor Providing Protocol

public protocol CursorProviding: AnyObject {
    var position: CGPoint { get }
}

// MARK: - System Cursor Provider

public final class SystemCursorProvider: CursorProviding {
    public init() {}

    public var position: CGPoint {
        NSEvent.mouseLocation.flippedToQuartz
    }
}

// MARK: - Frontmost Window Providing Protocol

public protocol FrontmostWindowProviding: AnyObject {
    func frontmostWindowFrame() -> CGRect?
    func startObserving(handler: @escaping () -> Void)
    func stopObserving()
}

// MARK: - System Frontmost Window Provider

public final class SystemFrontmostWindowProvider: FrontmostWindowProviding {
    private var observer: NSObjectProtocol?
    private var handler: (() -> Void)?

    public init() {}

    public func frontmostWindowFrame() -> CGRect? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let pid = app.processIdentifier
        let axApp = AXUIElementCreateApplication(pid)

        var focusedWindow: AnyObject?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &focusedWindow) == .success else {
            return nil
        }

        let window = focusedWindow as! AXUIElement

        var positionValue: AnyObject?
        var sizeValue: AnyObject?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success else {
            return nil
        }

        var position = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)

        return CGRect(origin: position, size: size)
    }

    public func startObserving(handler: @escaping () -> Void) {
        self.handler = handler
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handler?()
        }
    }

    public func stopObserving() {
        if let observer = observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observer = nil
        handler = nil
    }

    deinit {
        stopObserving()
    }
}

// MARK: - Accessibility Permission

public enum AccessibilityPermission {
    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    public static func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}

// MARK: - Focus Tracker

public final class FocusTracker {
    private let displayProvider: DisplayProviding
    private let cursorProvider: CursorProviding
    private let frontmostWindowProvider: FrontmostWindowProviding
    /// Debounce before recomputing the active display, in seconds.
    public var dimmingDelay: TimeInterval
    private var delayTimer: Timer?
    private var pollTimer: Timer?
    private var lastPolledDisplay: CGDirectDisplayID?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    public private(set) var activeDisplayID: CGDirectDisplayID?
    public var onActiveDisplayChanged: ((CGDirectDisplayID?) -> Void)?

    public init(
        displayProvider: DisplayProviding,
        cursorProvider: CursorProviding? = nil,
        frontmostWindowProvider: FrontmostWindowProviding? = nil,
        dimmingDelay: TimeInterval = 0.5
    ) {
        self.displayProvider = displayProvider
        self.cursorProvider = cursorProvider ?? SystemCursorProvider()
        self.frontmostWindowProvider = frontmostWindowProvider ?? SystemFrontmostWindowProvider()
        self.dimmingDelay = dimmingDelay
    }

    public func start() {
        startEventTap()
        startPolling()
        frontmostWindowProvider.startObserving { [weak self] in
            self?.scheduleUpdate()
        }
        updateFocus()
    }

    public func stop() {
        stopEventTap()
        stopPolling()
        frontmostWindowProvider.stopObserving()
        delayTimer?.invalidate()
        delayTimer = nil
    }

    /// Immediately recalculate the active display. Exposed for testing.
    public func updateFocus() {
        let cursorPos = cursorProvider.position
        let cursorDisplay = displayProvider.displayContaining(point: cursorPos)

        // Prefer cursor location; fall back to frontmost window center
        var newActive = cursorDisplay
        if newActive == nil, let windowFrame = frontmostWindowProvider.frontmostWindowFrame() {
            let center = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
            newActive = displayProvider.displayContaining(point: center)
        }

        if newActive != activeDisplayID {
            activeDisplayID = newActive
            NSLog("HazeDebug: activeDisplay changed -> %@", newActive.map { String($0) } ?? "nil")
            onActiveDisplayChanged?(newActive)
        }
    }

    // MARK: - Private

    private func scheduleUpdate() {
        delayTimer?.invalidate()
        if dimmingDelay <= 0 {
            updateFocus()
            return
        }
        delayTimer = Timer.scheduledTimer(withTimeInterval: dimmingDelay, repeats: false) { [weak self] _ in
            self?.updateFocus()
        }
    }

    private func startPolling() {
        // A lightweight cursor poll makes focus tracking work even when the app is not
        // trusted for Accessibility / Input Monitoring (in that case the event tap is
        // created but receives no events). 4 Hz is negligible CPU.
        stopPolling()
        lastPolledDisplay = currentCursorDisplay()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let display = self.currentCursorDisplay()
            if display != self.lastPolledDisplay {
                self.lastPolledDisplay = display
                self.scheduleUpdate()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func currentCursorDisplay() -> CGDirectDisplayID? {
        displayProvider.displayContaining(point: cursorProvider.position)
    }

    private func startEventTap() {
        let eventMask: CGEventMask = (1 << CGEventType.mouseMoved.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: eventMask,
            callback: { _, _, _, userInfo in
                guard let userInfo = userInfo else { return nil }
                let tracker = Unmanaged<FocusTracker>.fromOpaque(userInfo).takeUnretainedValue()
                DispatchQueue.main.async {
                    tracker.scheduleUpdate()
                }
                return nil
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            NSLog("HazeDebug: CGEvent.tapCreate returned nil (trusted=%@)", AccessibilityPermission.isTrusted ? "true" : "false")
            return
        }
        NSLog("HazeDebug: CGEvent.tapCreate ok (trusted=%@)", AccessibilityPermission.isTrusted ? "true" : "false")

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let source = runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func stopEventTap() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        eventTap = nil
        runLoopSource = nil
    }

    deinit {
        stop()
    }
}

// MARK: - Coordinate Conversion

extension NSPoint {
    /// Convert from AppKit screen coordinates (origin bottom-left) to Quartz/CG coordinates (origin top-left).
    var flippedToQuartz: CGPoint {
        guard let mainScreen = NSScreen.screens.first else { return self }
        return CGPoint(x: x, y: mainScreen.frame.height - y)
    }
}
