import Foundation
import CoreGraphics

// MARK: - Idle Time Providing

public protocol IdleTimeProviding: AnyObject {
    /// Seconds since the last user input event (HID), system-wide.
    var secondsSinceLastInput: TimeInterval { get }
}

/// Reads the system HID idle time via Quartz event services.
public final class SystemIdleTimeProvider: IdleTimeProviding {
    public init() {}

    public var secondsSinceLastInput: TimeInterval {
        CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: .init(rawValue: ~0)!  // kCGAnyInputEventType
        )
    }
}

// MARK: - Inactivity Monitor

/// Fires when the user has been idle longer than `timeout`, and again when
/// activity resumes. Drives the "dim everything after N minutes" behavior.
public final class InactivityMonitor {
    private let idleProvider: IdleTimeProviding
    private let pollInterval: TimeInterval
    private var timer: Timer?
    private(set) public var isIdle = false

    /// Idle threshold in seconds. `0` disables monitoring.
    public var timeout: TimeInterval {
        didSet {
            if timeout <= 0 {
                stop()
                if isIdle {
                    isIdle = false
                    onIdleChanged?(false)
                }
            } else if timer == nil {
                start()
            }
        }
    }

    public var onIdleChanged: ((Bool) -> Void)?

    public init(
        idleProvider: IdleTimeProviding? = nil,
        timeout: TimeInterval = 0,
        pollInterval: TimeInterval = 1.0
    ) {
        self.idleProvider = idleProvider ?? SystemIdleTimeProvider()
        self.timeout = timeout
        self.pollInterval = pollInterval
    }

    public func start() {
        guard timeout > 0 else { return }
        stop()
        let t = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // Keep firing while menus/tracking loops are active.
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Evaluate idle state once. Exposed for testing.
    public func tick() {
        guard timeout > 0 else { return }
        let idleNow = idleProvider.secondsSinceLastInput >= timeout
        if idleNow != isIdle {
            isIdle = idleNow
            onIdleChanged?(idleNow)
        }
    }

    deinit {
        stop()
    }
}
