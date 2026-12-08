import AppKit
import Foundation

/// Helpers for VoiceOver: spoken numbers/units in the active language and announcements.
enum Speech {
    private static var locale: Locale {
        Locale(identifier: AppLanguage.effective == .de ? "de_DE" : "en_US")
    }

    static func number(_ v: Double, digits: Int = 1) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.\(digits)f", v)
    }

    /// e.g. "3,0 Kilometer pro Stunde" / "1.9 miles per hour"
    static func speed(kmh: Double) -> String {
        let u = SpeedUnit.effective
        let unit = u.isMph ? t("Meilen pro Stunde", "miles per hour") : t("Kilometer pro Stunde", "kilometers per hour")
        return "\(number(u.fromKmh(kmh))) \(unit)"
    }

    static func distance(km: Double) -> String {
        let u = SpeedUnit.effective
        let unit = u.isMph ? t("Meilen", "miles") : t("Kilometer", "kilometers")
        return "\(number(u.fromKmh(km), digits: 2)) \(unit)"
    }

    static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) " + (h == 1 ? t("Stunde", "hour") : t("Stunden", "hours"))) }
        if m > 0 { parts.append("\(m) " + (m == 1 ? t("Minute", "minute") : t("Minuten", "minutes"))) }
        if s > 0 || parts.isEmpty { parts.append("\(s) " + (s == 1 ? t("Sekunde", "second") : t("Sekunden", "seconds"))) }
        return parts.joined(separator: " ")
    }

    /// Spoken by VoiceOver (no effect when VoiceOver is off).
    static func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}
