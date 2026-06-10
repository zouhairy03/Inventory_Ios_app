//
//  ThemeManager.swift
//  inventory app
//
//  Created by Zouhair Youssef on 2/6/2026.
//

//
//  ThemeManager.swift
//  inventory app
//
//  Preset themes: each bundles an accent color pair (for the brand gradient)
//  and a preferred color scheme (light / dark / follow system). Persisted and
//  applied app-wide via `.tint` and `.preferredColorScheme`.
//

import SwiftUI
import Observation

// MARK: - Color scheme preference

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    /// nil = follow the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }

    var labelKey: String {   // localization key
        switch self {
        case .system: return "appearance.system"
        case .light:  return "appearance.light"
        case .dark:   return "appearance.dark"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max.fill"
        case .dark:   return "moon.fill"
        }
    }
}

// MARK: - Preset themes

enum AppTheme: String, CaseIterable, Identifiable {
    case indigo      // the original look
    case ocean
    case sunset
    case forest
    case mono        // graphite, mode-driven
    case midnight    // dark-first neon

    var id: String { rawValue }

    /// Two hex stops for the brand gradient + tint accent (first stop).
    var hexes: (String, String) {
        switch self {
        case .indigo:   return ("6366F1", "8B5CF6")
        case .ocean:    return ("0EA5E9", "2563EB")
        case .sunset:   return ("F97316", "EC4899")
        case .forest:   return ("10B981", "059669")
        case .mono:     return ("64748B", "475569")
        case .midnight: return ("8B5CF6", "22D3EE")
        }
    }

    /// The mode this preset ships with (user can still override separately).
    var defaultMode: AppearanceMode {
        switch self {
        case .midnight: return .dark
        default:        return .system
        }
    }

    var accent: Color {
        let hex: String = hexes.0
        return Color(hex: hex)
    }
    var accent2: Color {
        let hex: String = hexes.1
        return Color(hex: hex)
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [accent, accent2],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Localization key for the preset's display name.
    var nameKey: String { "theme.\(rawValue)" }
}

// MARK: - Manager

@Observable
final class ThemeManager {
    static let themeKey = "appTheme"
    static let modeKey  = "appearanceMode"

    var theme: AppTheme {
        didSet {
            Theme.current = theme
            UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
        }
    }
    var mode: AppearanceMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey) }
    }

    init() {
        let t = UserDefaults.standard.string(forKey: Self.themeKey)
            .flatMap(AppTheme.init) ?? .indigo
        let m = UserDefaults.standard.string(forKey: Self.modeKey)
            .flatMap(AppearanceMode.init) ?? t.defaultMode
        self.theme = t
        self.mode  = m
        Theme.current = t   // sync the static tokens at launch
    }

    /// Selecting a preset also adopts its default mode (user can re-toggle after).
    func select(_ t: AppTheme) {
        theme = t
        mode = t.defaultMode
        Haptics.tap()
    }
}
