import Foundation
import CoreGraphics
import AppKit
import QuartzCore

// MARK: - Overlay Window Protocol

public protocol OverlayWindowProtocol: AnyObject {
    var targetDisplayID: CGDirectDisplayID { get }
    var currentOpacity: CGFloat { get }
    var frame: CGRect { get }
    var isClickThrough: Bool { get }
    var isVisible: Bool { get }
    func fadeIn(to opacity: CGFloat, duration: TimeInterval)
    func fadeOut(duration: TimeInterval)
    func close()
}

// MARK: - Overlay Window Factory

public protocol OverlayWindowFactory: AnyObject {
    func makeOverlay(for displayID: CGDirectDisplayID, frame: CGRect) -> OverlayWindowProtocol
}

// MARK: - Real Overlay Window

public final class DimOverlayWindow: NSWindow, OverlayWindowProtocol {
    public let targetDisplayID: CGDirectDisplayID
    public var currentOpacity: CGFloat = 0
    public var isClickThrough: Bool { ignoresMouseEvents }
    public override var isVisible: Bool { isKeyWindow || alphaValue > 0 }

    public init(displayID: CGDirectDisplayID, frame: CGRect) {
        self.targetDisplayID = displayID
        // `frame` comes from CGDisplayBounds (Quartz global coordinates: origin top-left of the primary display, +y down),
        // while NSWindow(contentRect:) expects AppKit screen coordinates (origin bottom-left of the primary display, +y up).
        // Passing the Quartz rect straight through puts overlays on the wrong display whenever the secondary display is
        // positioned above/left of the primary one.
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.screens.first?.frame.height
            ?? frame.maxY
        super.init(
            contentRect: Self.appKitFrame(fromQuartzFrame: frame, primaryHeight: primaryHeight),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        // Must sit above the menu bar (mainMenu = 24, statusBar = 25, incl. status items)
        // so the overlay also dims the menu bar strip of an inactive display.
        // Clicks still pass through (ignoresMouseEvents = true).
        self.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        self.backgroundColor = .black
        self.alphaValue = 0
        self.isOpaque = false
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.sharingType = .none
        self.collectionBehavior = [.stationary, .canJoinAllSpaces, .fullScreenAuxiliary]
        self.isReleasedWhenClosed = false
    }

    /// Converts a rect in Quartz global display coordinates (origin top-left of primary, +y down)
    /// into AppKit screen coordinates (origin bottom-left of primary, +y up).
    public static func appKitFrame(fromQuartzFrame frame: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: frame.origin.x,
            y: primaryHeight - frame.origin.y - frame.height,
            width: frame.width,
            height: frame.height
        )
    }

    public func fadeIn(to opacity: CGFloat, duration: TimeInterval) {
        currentOpacity = opacity
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.animator().alphaValue = opacity
        }
    }

    public func fadeOut(duration: TimeInterval) {
        currentOpacity = 0
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.orderOut(nil)
        })
    }

    public override func close() {
        currentOpacity = 0
        super.close()
    }
}

// MARK: - System Overlay Factory

public final class SystemOverlayFactory: OverlayWindowFactory {
    public init() {}

    public func makeOverlay(for displayID: CGDirectDisplayID, frame: CGRect) -> OverlayWindowProtocol {
        DimOverlayWindow(displayID: displayID, frame: frame)
    }
}

// MARK: - Dim Policy

/// Decides, per display, whether it should be dimmed and at what opacity.
/// Lets callers honor per-display overrides, the "dim built-in" preference,
/// and an inactivity ("dim everything") mode without leaking UI concerns
/// into the controller.
public protocol DimPolicy {
    /// Returns the opacity to dim `display` to, or `nil` to leave it clear.
    /// `isActive` is true for the display the user is currently focused on.
    func opacity(for display: DisplayInfo, isActive: Bool) -> CGFloat?
}

/// Default policy: dim every connected display except the active one,
/// at a single global opacity.
public struct DefaultDimPolicy: DimPolicy {
    public let opacity: CGFloat
    public init(opacity: CGFloat) {
        self.opacity = min(max(opacity, 0.0), 1.0)
    }
    public func opacity(for display: DisplayInfo, isActive: Bool) -> CGFloat? {
        isActive ? nil : opacity
    }
}

// MARK: - Dim Controller

public final class DimController {
    private let displayProvider: DisplayProviding
    private let overlayFactory: OverlayWindowFactory
    private var overlays: [CGDirectDisplayID: OverlayWindowProtocol] = [:]

    public var opacity: CGFloat {
        didSet { opacity = min(max(opacity, 0.0), 1.0) }
    }
    public var animationDuration: TimeInterval

    /// Optional override that drives per-display dimming decisions.
    /// When `nil`, falls back to the single global `opacity`.
    public var policy: DimPolicy?

    public init(
        displayProvider: DisplayProviding,
        overlayFactory: OverlayWindowFactory? = nil,
        opacity: CGFloat = 0.5,
        animationDuration: TimeInterval = 0.5
    ) {
        self.displayProvider = displayProvider
        self.overlayFactory = overlayFactory ?? SystemOverlayFactory()
        self.opacity = min(max(opacity, 0.0), 1.0)
        self.animationDuration = animationDuration
    }

    /// Update overlays based on which display is currently active.
    public func updateOverlays(activeDisplayID: CGDirectDisplayID?) {
        let currentDisplays = displayProvider.connectedDisplays()
        let currentIDs = Set(currentDisplays.map(\.id))

        // Remove overlays for displays that no longer exist
        for (id, overlay) in overlays where !currentIDs.contains(id) {
            overlay.close()
            overlays.removeValue(forKey: id)
        }

        let effectivePolicy = policy ?? DefaultDimPolicy(opacity: opacity)

        // For each connected display, manage its overlay
        for display in currentDisplays {
            let targetOpacity = effectivePolicy.opacity(
                for: display,
                isActive: display.id == activeDisplayID
            )

            if let target = targetOpacity {
                // Display should be dimmed: create or update overlay
                if let existing = overlays[display.id] {
                    if abs(existing.currentOpacity - target) > 0.001 {
                        existing.fadeIn(to: target, duration: animationDuration)
                    }
                } else {
                    let overlay = overlayFactory.makeOverlay(for: display.id, frame: display.frame)
                    overlay.fadeIn(to: target, duration: animationDuration)
                    overlays[display.id] = overlay
                }
            } else {
                // Display should be clear: fade out and remove overlay if present
                if let overlay = overlays[display.id] {
                    overlay.fadeOut(duration: animationDuration)
                    overlays.removeValue(forKey: display.id)
                }
            }
        }
    }

    /// Remove all overlays.
    public func removeAllOverlays() {
        for (_, overlay) in overlays {
            overlay.close()
        }
        overlays.removeAll()
    }

    deinit {
        removeAllOverlays()
    }
}
