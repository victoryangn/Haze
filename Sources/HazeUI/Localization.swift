import SwiftUI

/// In-app language override (English / 简体中文) with instant switching.
/// Stored in UserDefaults under "haze.language"; defaults to the system language
/// when the key is absent.
public final class LanguageManager: ObservableObject {
    public static let shared = LanguageManager()

    public enum Language: String, CaseIterable, Identifiable {
        case en = "en"
        case zhHans = "zh-Hans"

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .en: return "English"
            case .zhHans: return "简体中文"
            }
        }
    }

    @Published public var language: Language {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "haze.language") }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: "haze.language"),
           let stored = Language(rawValue: raw) {
            self.language = stored
        } else if Locale.preferredLanguages.first?.hasPrefix("zh") == true {
            self.language = .zhHans
        } else {
            self.language = .en
        }
    }

    /// Translate an English key into the current language (falls back to the key).
    public func t(_ key: String) -> String {
        switch language {
        case .en: return key
        case .zhHans: return Self.zhHans[key] ?? key
        }
    }

    private static let zhHans: [String: String] = [
        // Menu bar popover
        "Dim Level": "亮度",
        "Delay": "延迟",
        "Fade Duration": "渐变时长",
        "Dim built-in display": "同时调暗内置屏",
        "Displays": "显示器",
        "Quit": "退出",
        "Language": "语言",

        // Settings tabs
        "General": "通用",
        "Behavior": "行为",
        "About": "关于",

        // General tab
        "Launch at login": "登录时启动",
        "Default Dim Level": "默认亮度",
        "Default Delay": "默认延迟",
        "Global Hotkey": "全局快捷键",
        "Press Cmd+Shift+D to toggle dimming": "按 Cmd+Shift+D 开关调暗",
        "Show icon only with external display": "仅连接外接显示器时显示菜单栏图标",
        "No external display — the menu bar icon is hidden.": "未检测到外接显示器，菜单栏图标已隐藏。",

        // Displays tab
        "No displays detected.": "未检测到显示器。",

        // Behavior tab
        "Inactivity Timeout": "空闲超时",
        "Dim all screens after a period of inactivity": "一段时间无操作后调暗全部屏幕",
        "Off": "关闭",

        // About tab
        "Version 1.3.2": "版本 1.3.2",

        // Dim presets
        "Black": "全黑",
        "Dark": "较暗",
        "Medium": "中等",
        "Light": "较亮",
        "Bright": "很亮",
        "Dim inactive monitors for distraction-free focus.": "调暗非激活显示器，专注当前屏幕。"
    ]
}
