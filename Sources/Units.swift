import Foundation

/// Display unit setting. The treadmill itself always works in km/h; this only changes what the UI shows.
enum SpeedUnit: String, CaseIterable, Identifiable {
    case auto, kmh, mph
    var id: String { rawValue }

    static let storageKey = "speedUnit"
    static let kmPerMile = 1.609344

    static var current: SpeedUnit {
        SpeedUnit(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "auto") ?? .auto
    }

    /// mph where road speeds are in miles (US, UK), km/h everywhere else.
    static var autoResolved: SpeedUnit {
        Locale.current.measurementSystem == .metric ? .kmh : .mph
    }

    static var effective: SpeedUnit { current == .auto ? autoResolved : current }

    var isMph: Bool { self == .mph }
    var speedLabel: String { isMph ? "mph" : "km/h" }
    var distanceLabel: String { isMph ? "mi" : "km" }

    /// km/h → display unit
    func fromKmh(_ kmh: Double) -> Double { isMph ? kmh / Self.kmPerMile : kmh }
    /// display unit → km/h
    func toKmh(_ v: Double) -> Double { isMph ? v * Self.kmPerMile : v }

    /// Step for the −/+ buttons and arrow keys, in display units.
    var step: Double { isMph ? 0.25 : 0.5 }

    /// Preset buttons, in display units.
    var presets: [Double] { isMph ? [1.0, 1.5, 2.0, 2.5, 3.0, 3.5] : [2.0, 3.0, 4.0, 5.0, 6.0] }
}
