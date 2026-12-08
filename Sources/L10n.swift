import Foundation

/// Language setting: "system" follows macOS, otherwise "de" or "en".
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, de, en
    var id: String { rawValue }

    static let storageKey = "language"

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "system") ?? .system
    }

    /// German for German-language systems (Germany, Austria, Switzerland, …), English everywhere else.
    static var systemResolved: AppLanguage {
        let first = Locale.preferredLanguages.first ?? "en"
        return Locale(identifier: first).language.languageCode?.identifier == "de" ? .de : .en
    }

    static var effective: AppLanguage {
        current == .system ? systemResolved : current
    }
}

/// Returns the German or English text depending on the active language.
func t(_ de: String, _ en: String) -> String {
    AppLanguage.effective == .de ? de : en
}
