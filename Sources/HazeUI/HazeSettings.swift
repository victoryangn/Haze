import SwiftUI

/// AppStorage-backed settings model for Haze.
public final class HazeSettings: ObservableObject {
    public static let shared = HazeSettings()

    // MARK: - Global State

    @AppStorage("haze.enabled") public var isEnabled: Bool = false
    @AppStorage("haze.dimLevel") public var dimLevel: Double = 0.5
    @AppStorage("haze.delay") public var delay: Double = 0.0
    @AppStorage("haze.fadeDuration") public var fadeDuration: Double = 0.5
    @AppStorage("haze.dimBuiltIn") public var dimBuiltIn: Bool = false
    @AppStorage("haze.launchAtLogin") public var launchAtLogin: Bool = false
    @AppStorage("haze.inactivityTimeout") public var inactivityTimeout: Double = 0.0
    @AppStorage("haze.showOnlyWithExternal") public var showOnlyWithExternal: Bool = false

    // MARK: - Per-Display Overrides

    @Published public var displayEnabled: [String: Bool] = [:] {
        didSet { saveDisplayEnabled() }
    }

    @Published public var displayDimLevel: [String: Double] = [:] {
        didSet { saveDisplayDimLevel() }
    }

    public init() {
        loadDisplayEnabled()
        loadDisplayDimLevel()
    }

    // MARK: - Per-Display Accessors

    public func isDisplayEnabled(_ displayID: UInt32) -> Bool {
        displayEnabled[String(displayID)] ?? true
    }

    public func setDisplayEnabled(_ displayID: UInt32, enabled: Bool) {
        displayEnabled[String(displayID)] = enabled
    }

    public func dimLevelForDisplay(_ displayID: UInt32) -> Double? {
        displayDimLevel[String(displayID)]
    }

    /// Clear all per-display dim overrides so the global dim level / preset applies everywhere.
    public func clearPerDisplayDimLevels() {
        displayDimLevel.removeAll()
    }

    public func setDimLevel(_ displayID: UInt32, level: Double) {
        displayDimLevel[String(displayID)] = level
    }

    // MARK: - Persistence

    private func saveDisplayEnabled() {
        if let data = try? JSONEncoder().encode(displayEnabled) {
            UserDefaults.standard.set(data, forKey: "haze.displayEnabled")
        }
    }

    private func loadDisplayEnabled() {
        if let data = UserDefaults.standard.data(forKey: "haze.displayEnabled"),
           let decoded = try? JSONDecoder().decode([String: Bool].self, from: data) {
            displayEnabled = decoded
        }
    }

    private func saveDisplayDimLevel() {
        if let data = try? JSONEncoder().encode(displayDimLevel) {
            UserDefaults.standard.set(data, forKey: "haze.displayDimLevel")
        }
    }

    private func loadDisplayDimLevel() {
        if let data = UserDefaults.standard.data(forKey: "haze.displayDimLevel"),
           let decoded = try? JSONDecoder().decode([String: Double].self, from: data) {
            displayDimLevel = decoded
        }
    }
}


/// Named dimming presets shown as a compact picker in the menu bar and Settings.
/// Level = overlay opacity: 1.0 = fully black, 0.0 = no dimming.
public struct DimPreset: Equatable {
    public let key: String
    public let level: Double

    public static let all: [DimPreset] = [
        DimPreset(key: "Black", level: 1.0),
        DimPreset(key: "Dark", level: 0.75),
        DimPreset(key: "Medium", level: 0.5),
        DimPreset(key: "Light", level: 0.25),
        DimPreset(key: "Bright", level: 0.0)
    ]

    /// Nearest preset level for an arbitrary slider value (keeps Picker selection valid).
    public static func nearest(to level: Double) -> Double {
        all.min { abs($0.level - level) < abs($1.level - level) }?.level ?? level
    }
}
