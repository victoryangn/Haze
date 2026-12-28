import SwiftUI
import AppKit
import HazeEngine

/// Settings window with tabbed interface.
public struct SettingsView: View {
    @ObservedObject var settings: HazeSettings
    @ObservedObject private var lang = LanguageManager.shared
    let displays: [DisplayInfo]

    public init(settings: HazeSettings, displays: [DisplayInfo]) {
        self.settings = settings
        self.displays = displays
    }

    public var body: some View {
        TabView {
            GeneralTab(settings: settings)
                .tabItem {
                    Label(lang.t("General"), systemImage: "gear")
                }

            DisplaysTab(settings: settings, displays: displays)
                .tabItem {
                    Label(lang.t("Displays"), systemImage: "display.2")
                }

            BehaviorTab(settings: settings)
                .tabItem {
                    Label(lang.t("Behavior"), systemImage: "brain")
                }

            AboutTab()
                .tabItem {
                    Label(lang.t("About"), systemImage: "info.circle")
                }
        }
        // Explicit Quit affordance, visible on every tab: when the menu bar icon
        // is hidden (LSUIElement app with no Dock icon) the Settings window must
        // still offer an obvious way out; ⌘Q is bound too.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Text(lang.t("You can reopen Haze from Finder or Spotlight to show this window."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(lang.t("Quit Haze")) {
                        NSApplication.shared.terminate(nil)
                    }
                    .keyboardShortcut("q", modifiers: .command)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
        }
        .padding(20)
    }
}

// MARK: - General Tab

struct GeneralTab: View {
    @ObservedObject var settings: HazeSettings
    @ObservedObject private var lang = LanguageManager.shared
    @ObservedObject private var menuBarVisibility = MenuBarVisibility.shared

    var body: some View {
        Form {
            Toggle(lang.t("Launch at login"), isOn: $settings.launchAtLogin)

            VStack(alignment: .leading, spacing: 6) {
                Text(lang.t("Menu bar icon"))
                    .font(.subheadline)
                Picker("", selection: $settings.menuBarIconMode) {
                    Text(lang.t("Automatic (only with external display)"))
                        .tag(MenuBarIconMode.auto)
                    Text(lang.t("Always show"))
                        .tag(MenuBarIconMode.always)
                    Text(lang.t("Always hide"))
                        .tag(MenuBarIconMode.hidden)
                }
                .labelsHidden()
                .pickerStyle(.radioGroup)
                if settings.menuBarIconMode == .auto && !menuBarVisibility.isInserted {
                    Text(lang.t("No external display — the menu bar icon is hidden."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else if settings.menuBarIconMode == .hidden {
                    Text(lang.t("The menu bar icon is hidden. Reopen Haze to show Settings."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            HStack {
                Text(lang.t("Language"))
                Spacer()
                Picker("", selection: $lang.language) {
                    ForEach(LanguageManager.Language.allCases) { language in
                        Text(language.label).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 180)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Default Dim Level"))
                    .font(.subheadline)
                HStack {
                    Slider(value: $settings.dimLevel, in: 0.0...1.0, step: 0.05)
                    Text("\(Int((settings.dimLevel * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                Picker("", selection: Binding(
                    get: { DimPreset.nearest(to: settings.dimLevel) },
                    set: { level in
                        settings.clearPerDisplayDimLevels()
                        settings.dimLevel = level
                    }
                )) {
                    ForEach(DimPreset.all, id: \.level) { preset in
                        Text(lang.t(preset.key)).tag(preset.level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Default Delay"))
                    .font(.subheadline)
                HStack {
                    Slider(value: $settings.delay, in: 0...3, step: 0.25)
                    Text(String(format: "%.1fs", settings.delay))
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Fade Duration"))
                    .font(.subheadline)
                HStack {
                    Slider(value: $settings.fadeDuration, in: 0.1...2.0, step: 0.05)
                    Text(String(format: "%.2fs", settings.fadeDuration))
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Global Hotkey"))
                    .font(.subheadline)
                Text(lang.t("Press Cmd+Shift+D to toggle dimming"))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

        }
        .padding()
    }
}

// MARK: - Displays Tab

struct DisplaysTab: View {
    @ObservedObject var settings: HazeSettings
    @ObservedObject private var lang = LanguageManager.shared
    let displays: [DisplayInfo]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if displays.isEmpty {
                Text(lang.t("No displays detected."))
                    .foregroundColor(.secondary)
            } else {
                ForEach(displays, id: \.id) { display in
                    DisplaySettingsRow(display: display, settings: settings)
                    Divider()
                }
            }
            Spacer()
        }
        .padding()
    }
}

struct DisplaySettingsRow: View {
    let display: DisplayInfo
    @ObservedObject var settings: HazeSettings
    @ObservedObject private var lang = LanguageManager.shared

    var isEnabled: Binding<Bool> {
        Binding(
            get: { settings.isDisplayEnabled(display.id) },
            set: { settings.setDisplayEnabled(display.id, enabled: $0) }
        )
    }

    var dimLevel: Binding<Double> {
        Binding(
            get: { settings.dimLevelForDisplay(display.id) ?? settings.dimLevel },
            set: { settings.setDimLevel(display.id, level: $0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                Text(display.name)
                    .font(.headline)
                Spacer()
                Toggle("", isOn: isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            if settings.isDisplayEnabled(display.id) {
                HStack {
                    Text(lang.t("Dim Level"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Slider(value: dimLevel, in: 0.0...1.0, step: 0.05)
                    Text("\(Int((dimLevel.wrappedValue * 100).rounded()))%")
                        .font(.caption)
                        .monospacedDigit()
                        .frame(width: 35, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: - Behavior Tab

struct BehaviorTab: View {
    @ObservedObject var settings: HazeSettings
    @ObservedObject private var lang = LanguageManager.shared

    var body: some View {
        Form {
            Toggle(lang.t("Dim built-in display"), isOn: $settings.dimBuiltIn)

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Inactivity Timeout"))
                    .font(.subheadline)
                Text(lang.t("Dim all screens after a period of inactivity"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack {
                    Slider(value: $settings.inactivityTimeout, in: 0...30, step: 1)
                    Text(settings.inactivityTimeout == 0 ? lang.t("Off") : "\(Int(settings.inactivityTimeout))m")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
            }
        }
        .padding()
    }
}

// MARK: - About Tab

struct AboutTab: View {
    @ObservedObject private var lang = LanguageManager.shared

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text("Haze")
                .font(.title)
                .fontWeight(.bold)
            Text(lang.t("Version 1.4.0"))
                .font(.subheadline)
                .foregroundColor(.secondary)
            Text(lang.t("Dim inactive monitors for distraction-free focus."))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}
