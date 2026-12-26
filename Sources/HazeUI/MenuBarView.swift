import SwiftUI
import HazeEngine

/// Main menu bar popover view.
public struct MenuBarView: View {
    @ObservedObject var viewModel: HazeViewModel
    @ObservedObject var settings: HazeSettings
    @ObservedObject private var lang = LanguageManager.shared
    @State private var showSettings = false

    public init(viewModel: HazeViewModel) {
        self.viewModel = viewModel
        self.settings = viewModel.settings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with toggle
            HStack {
                Text("Haze")
                    .font(.headline)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { settings.isEnabled },
                    set: { viewModel.setEnabled($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }

            Divider()

            // Dim level slider
            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Dim Level"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                HStack {
                    Image(systemName: "sun.max")
                        .foregroundColor(.secondary)
                    Slider(value: Binding(
                        get: { settings.dimLevel },
                        set: { viewModel.setDimLevel($0) }
                    ), in: 0.0...1.0, step: 0.05)
                    Image(systemName: "moon.fill")
                        .foregroundColor(.secondary)
                }
                Picker("", selection: Binding(
                    get: { DimPreset.nearest(to: settings.dimLevel) },
                    set: { level in
                        settings.clearPerDisplayDimLevels()
                        viewModel.setDimLevel(level)
                    }
                )) {
                    ForEach(DimPreset.all, id: \.level) { preset in
                        Text(lang.t(preset.key)).tag(preset.level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("\(Int((settings.dimLevel * 100).rounded()))%")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Delay slider
            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Delay"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Slider(value: $settings.delay, in: 0...3, step: 0.25)
                Text(String(format: "%.1fs", settings.delay))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Fade duration slider
            VStack(alignment: .leading, spacing: 4) {
                Text(lang.t("Fade Duration"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Slider(value: $settings.fadeDuration, in: 0.1...2.0, step: 0.05)
                Text(String(format: "%.2fs", settings.fadeDuration))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            // Dim built-in display toggle + language picker
            VStack(alignment: .leading, spacing: 8) {
                Toggle(lang.t("Dim built-in display"), isOn: $settings.dimBuiltIn)
                    .font(.subheadline)

                HStack {
                    Text(lang.t("Language"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    Picker("", selection: $lang.language) {
                        ForEach(LanguageManager.Language.allCases) { language in
                            Text(language.label).tag(language)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 110)
                }
            }

            // Connected displays
            if viewModel.displays.count > 1 {
                Divider()
                Text(lang.t("Displays"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                ForEach(viewModel.displays, id: \.id) { display in
                    DisplayToggleRow(display: display, settings: settings)
                }
            }

            Divider()

            // Footer
            HStack {
                Button(action: { showSettings = true }) {
                    Image(systemName: "gear")
                }
                .buttonStyle(.plain)
                Spacer()
                Button(lang.t("Quit")) {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(width: 280)
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: settings, displays: viewModel.displays)
                .frame(minWidth: 450, minHeight: 350)
        }
    }
}

struct DisplayToggleRow: View {
    let display: DisplayInfo
    @ObservedObject var settings: HazeSettings

    var isEnabled: Binding<Bool> {
        Binding(
            get: { settings.isDisplayEnabled(display.id) },
            set: { settings.setDisplayEnabled(display.id, enabled: $0) }
        )
    }

    var body: some View {
        Toggle(display.name, isOn: isEnabled)
            .font(.subheadline)
    }
}
