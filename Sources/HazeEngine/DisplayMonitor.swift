import Foundation
import CoreGraphics
import AppKit

// MARK: - Display Info

public struct DisplayInfo: Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let frame: CGRect
    public let name: String
    public let isBuiltIn: Bool

    public init(id: CGDirectDisplayID, frame: CGRect, name: String, isBuiltIn: Bool) {
        self.id = id
        self.frame = frame
        self.name = name
        self.isBuiltIn = isBuiltIn
    }
}

// MARK: - Display Providing Protocol

public protocol DisplayProviding: AnyObject {
    func connectedDisplays() -> [DisplayInfo]
    func displayContaining(point: CGPoint) -> CGDirectDisplayID?
    func startObservingReconfiguration(handler: @escaping () -> Void)
    func stopObservingReconfiguration()
}

// MARK: - System Display Provider

public final class SystemDisplayProvider: DisplayProviding {
    private var reconfigurationHandler: (() -> Void)?

    public init() {}

    public func connectedDisplays() -> [DisplayInfo] {
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(16, &displayIDs, &displayCount)

        return (0..<Int(displayCount)).compactMap { i in
            let id = displayIDs[i]
            let bounds = CGDisplayBounds(id)
            let isBuiltIn = CGDisplayIsBuiltin(id) != 0
            let name = screenName(for: id) ?? "Display \(id)"
            return DisplayInfo(id: id, frame: bounds, name: name, isBuiltIn: isBuiltIn)
        }
    }

    public func displayContaining(point: CGPoint) -> CGDirectDisplayID? {
        var displayID: CGDirectDisplayID = 0
        var matchCount: UInt32 = 0
        CGGetDisplaysWithPoint(point, 1, &displayID, &matchCount)
        return matchCount > 0 ? displayID : nil
    }

    public func startObservingReconfiguration(handler: @escaping () -> Void) {
        reconfigurationHandler = handler
        CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, Unmanaged.passUnretained(self).toOpaque())
    }

    public func stopObservingReconfiguration() {
        CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback, Unmanaged.passUnretained(self).toOpaque())
        reconfigurationHandler = nil
    }

    fileprivate func handleReconfiguration() {
        reconfigurationHandler?()
    }

    private func screenName(for displayID: CGDirectDisplayID) -> String? {
        for screen in NSScreen.screens {
            if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
               screenNumber == displayID {
                return screen.localizedName
            }
        }
        return nil
    }
}

private func displayReconfigurationCallback(
    _ display: CGDirectDisplayID,
    _ flags: CGDisplayChangeSummaryFlags,
    _ userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo = userInfo else { return }
    if flags.contains(.beginConfigurationFlag) { return }
    let provider = Unmanaged<SystemDisplayProvider>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        provider.handleReconfiguration()
        // Like MonitorControl, re-check 1 s later so the display list has settled
        // after hot-plug / unplug (covers the "only with external display" icon rule).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            provider.handleReconfiguration()
        }
    }
}

// MARK: - Display Monitor

public final class DisplayMonitor {
    private let provider: DisplayProviding
    public private(set) var displays: [DisplayInfo]
    public var onDisplaysChanged: (() -> Void)?

    public init(provider: DisplayProviding? = nil) {
        let p = provider ?? SystemDisplayProvider()
        self.provider = p
        self.displays = p.connectedDisplays()
    }

    public func start() {
        provider.startObservingReconfiguration { [weak self] in
            self?.refresh()
        }
    }

    public func stop() {
        provider.stopObservingReconfiguration()
    }

    public func refresh() {
        let updated = provider.connectedDisplays()
        let changed = updated != displays
        displays = updated
        if changed {
            onDisplaysChanged?()
        }
    }

    public func displayContaining(point: CGPoint) -> CGDirectDisplayID? {
        provider.displayContaining(point: point)
    }

    deinit {
        stop()
    }
}
