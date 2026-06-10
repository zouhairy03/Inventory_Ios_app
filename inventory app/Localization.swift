//
//  Localization.swift
//  inventory app
//
//  In-code localization (English / French / Arabic) with full RTL support for
//  Arabic. Strings live in a dictionary keyed by a stable identifier, so there
//  are no .strings files or bundle/target steps to get wrong. Look up with
//  "key".loc  or  Text(key:).
//
//  Translations are added in batches; any missing key falls back to English,
//  and if English is missing too, the key itself is shown (so nothing crashes).
//

import SwiftUI
import Observation

// MARK: - Languages

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case french  = "fr"
    case arabic  = "ar"

    var id: String { rawValue }

    /// Shown in the picker, each in its own script.
    var nativeName: String {
        switch self {
        case .english: return "English"
        case .french:  return "Français"
        case .arabic:  return "العربية"
        }
    }

    var flag: String {
        switch self {
        case .english: return "🇬🇧"
        case .french:  return "🇫🇷"
        case .arabic:  return "🇲🇦"
        }
    }

    var isRTL: Bool { self == .arabic }

    var layoutDirection: LayoutDirection { isRTL ? .rightToLeft : .leftToRight }

    var locale: Locale { Locale(identifier: rawValue) }
}

// MARK: - Manager

@Observable
final class LocalizationManager {
    static let key = "appLanguage"

    var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Self.key) }
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.key)
            .flatMap(AppLanguage.init) {
            language = saved
        } else {
            // First launch: match the device language if we support it, else English.
            let code = Locale.current.language.languageCode?.identifier ?? "en"
            language = AppLanguage(rawValue: code) ?? .english
        }
    }

    func string(_ key: String) -> String {
        Localized.table[language]?[key]
            ?? Localized.table[.english]?[key]
            ?? key
    }

    /// Currency label per language (MAD / DH / د.م.).
    var currencyLabel: String {
        switch language {
        case .english: return "MAD"
        case .french:  return "DH"
        case .arabic:  return "د.م."
        }
    }
}

// MARK: - Global accessor
//
// A lightweight shared reference lets non-View code (e.g. Double.asCurrency in
// Theme.swift, PDF builders) localize without threading the environment through
// everything. The SwiftUI environment object stays the source of truth and
// keeps this in sync on change.

enum Loc {
    static var shared = LocalizationManager()
    static func t(_ key: String) -> String { shared.string(key) }
    static var currency: String { shared.currencyLabel }
    static var isRTL: Bool { shared.language.isRTL }
    /// The Locale matching the app's chosen language, for date/number formatting.
    static var locale: Locale { shared.language.locale }
}

// MARK: - Convenience

extension String {
    /// "dashboard.title".loc  →  localized string for the current language.
    var loc: String { Loc.t(self) }
}

extension Text {
    /// Text(key: "dashboard.title")  →  localized Text.
    init(key: String) { self.init(Loc.t(key)) }
}
