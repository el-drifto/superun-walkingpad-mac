import ServiceManagement
import SwiftUI

@main
struct WalkingPadApp: App {
    @StateObject private var tm = TreadmillManager()
    @AppStorage(AppLanguage.storageKey) private var language = "system"

    init() {
        UserDefaults.standard.register(defaults: ["verboseLog": false])
    }

    var body: some Scene {
        MenuBarExtra {
            ControlView().environmentObject(tm)
        } label: {
            MenuBarLabel().environmentObject(tm)
        }
        .menuBarExtraStyle(.window)

        Window(t("Über WalkingPad", "About WalkingPad"), id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)

        Window(t("Laufband-Log", "Treadmill Log"), id: "log") {
            LogView().environmentObject(tm)
        }
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var tm: TreadmillManager
    @AppStorage(SpeedUnit.storageKey) private var speedUnit = "auto"
    @AppStorage(AppLanguage.storageKey) private var language = "system"
    var body: some View {
        Group {
            if tm.status.state == .running {
                Text("🚶 \(fmt(SpeedUnit.effective.fromKmh(tm.status.speed)))")
            } else {
                Image(systemName: tm.isConnected ? "figure.walk" : "figure.walk.motion.trianglebadge.exclamationmark")
            }
        }
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if tm.status.state == .running {
            return "WalkingPad, " + t("läuft mit", "running at") + " " + Speech.speed(kmh: tm.status.speed)
        }
        return "WalkingPad, " + (tm.isConnected ? tm.status.state.label : tm.connection.label)
    }
}

struct ControlView: View {
    @EnvironmentObject var tm: TreadmillManager
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppLanguage.storageKey) private var language = "system"
    @AppStorage(SpeedUnit.storageKey) private var speedUnit = "auto"

    private var u: SpeedUnit { SpeedUnit.effective }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if tm.isConnected {
                speedDisplay
                stats
                controls
                speedControls
            } else {
                deviceList
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
        .id(language + speedUnit)
    }

    private var header: some View {
        HStack {
            Circle().fill(tm.isConnected ? Color.green : Color.orange).frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(tm.connection.label).font(.subheadline)
            Spacer()
            if tm.isConnected {
                Text(tm.protocolName).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var unit: String { u.speedLabel }

    private var speedDisplay: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(fmt(u.fromKmh(tm.status.speed)))
                .font(.system(size: 52, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(unit).foregroundStyle(.secondary)
            Spacer()
            Text(tm.status.state.label)
                .font(.callout.weight(.medium))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(stateColor.opacity(0.18), in: Capsule())
                .foregroundStyle(stateColor)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t("Aktuelle Geschwindigkeit", "Current speed") + " " + Speech.speed(kmh: tm.status.speed)
                            + ", " + tm.status.state.label)
    }

    private var stateColor: Color {
        switch tm.status.state {
        case .running: return .green
        case .paused, .countdown: return .orange
        default: return .secondary
        }
    }

    private var stats: some View {
        HStack {
            stat(t("Zeit", "Time"), tm.status.durationSec.map(timeString) ?? "–",
                 spoken: tm.status.durationSec.map(Speech.duration))
            stat(t("Strecke", "Distance"), tm.status.distanceKm.map { String(format: "%.2f %@", u.fromKmh($0), u.distanceLabel) } ?? "–",
                 spoken: tm.status.distanceKm.map { Speech.distance(km: $0) })
            stat(t("Schritte", "Steps"), tm.status.steps.map(String.init) ?? "–",
                 spoken: tm.status.steps.map(String.init))
            stat("kcal", tm.status.calories.map(String.init) ?? "–",
                 spoken: tm.status.calories.map { "\($0) " + t("Kilokalorien", "kilocalories") })
        }
    }

    private func stat(_ title: String, _ value: String, spoken: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.callout.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title == "kcal" ? t("Kalorien", "Calories") : title)
        .accessibilityValue(spoken ?? t("keine Daten", "no data"))
    }

    private var controls: some View {
        HStack(spacing: 10) {
            let running = tm.status.state == .running || tm.status.state == .countdown
            Button {
                tm.toggleStartPause()
            } label: {
                let countdown = tm.status.state == .countdown
                Label(countdown ? t("Abbrechen", "Cancel") : running ? t("Pause", "Pause") : t("Start", "Start"),
                      systemImage: countdown ? "xmark" : running ? "pause.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .keyboardShortcut(spaceShortcutEnabled ? KeyboardShortcut(.space, modifiers: []) : nil)
            .disabled(tm.status.state == .unknown)
            .buttonStyle(SolidButtonStyle(fill: tm.status.state == .countdown ? .cancelSlate : running ? .pauseOrange : .startGreen))

            Button(role: .destructive) {
                tm.stop()
            } label: {
                Label(t("Stopp", "Stop"), systemImage: "stop.fill").frame(maxWidth: .infinity)
            }
            .keyboardShortcut("s", modifiers: [])
            .buttonStyle(OutlineButtonStyle())
        }
    }

    /// Space as a global shortcut would hijack Space on a focused control (e.g. Stop) for
    /// VoiceOver and Full Keyboard Access users, so it is only active without them.
    private var spaceShortcutEnabled: Bool {
        !NSWorkspace.shared.isVoiceOverEnabled && !NSApp.isFullKeyboardAccessEnabled
    }

    private var speedControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(t("Zielgeschwindigkeit", "Target speed")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(fmt(u.fromKmh(tm.targetSpeed))) \(unit)").font(.caption.monospacedDigit())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(t("Zielgeschwindigkeit", "Target speed"))
            .accessibilityValue(Speech.speed(kmh: tm.targetSpeed))
            HStack {
                Button { tm.changeSpeed(by: -u.step, unit: u) } label: { Image(systemName: "minus") }
                    .keyboardShortcut(.downArrow, modifiers: [])
                    .accessibilityLabel(t("Langsamer", "Slower"))
                    .accessibilityHint(t("Verringert die Geschwindigkeit um \(Speech.number(u.step, digits: 2)). Taste Pfeil nach unten.",
                                         "Decreases the speed by \(Speech.number(u.step, digits: 2)). Down arrow key."))
                Slider(value: Binding(get: { u.fromKmh(tm.targetSpeed) },
                                      set: { tm.targetSpeed = min(max(u.toKmh(($0 * 10).rounded() / 10), tm.minSpeed), tm.maxSpeed) }),
                       in: u.fromKmh(tm.minSpeed)...u.fromKmh(tm.maxSpeed)) { editing in
                    if !editing { tm.applySpeed(tm.targetSpeed) }
                }
                .accessibilityLabel(t("Zielgeschwindigkeit", "Target speed"))
                .accessibilityValue(Speech.speed(kmh: tm.targetSpeed))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: tm.changeSpeed(by: u.step, unit: u)
                    case .decrement: tm.changeSpeed(by: -u.step, unit: u)
                    @unknown default: break
                    }
                }
                Button { tm.changeSpeed(by: u.step, unit: u) } label: { Image(systemName: "plus") }
                    .keyboardShortcut(.upArrow, modifiers: [])
                    .accessibilityLabel(t("Schneller", "Faster"))
                    .accessibilityHint(t("Erhöht die Geschwindigkeit um \(Speech.number(u.step, digits: 2)). Taste Pfeil nach oben.",
                                         "Increases the speed by \(Speech.number(u.step, digits: 2)). Up arrow key."))
            }
            HStack {
                ForEach(presets, id: \.self) { v in
                    Button(fmt(v)) { tm.applySpeed(u.toKmh(v)) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Speech.speed(kmh: u.toKmh(v)))
                }
            }
            favoritesRow
        }
    }

    private var favoritesRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(t("Meine Geschwindigkeiten", "My speeds")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(t("Rechtsklick = ändern", "Right-click to edit"))
                    .font(.caption2).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            HStack {
                ForEach(0..<TreadmillManager.favoriteCount, id: \.self) { i in
                    favoriteButton(i)
                }
            }
        }
    }

    @ViewBuilder
    private func favoriteButton(_ i: Int) -> some View {
        let key = KeyEquivalent(Character(String(i + 1)))
        if let v = tm.favorites[i] {
            Button { tm.applyFavorite(i) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "star.fill").foregroundStyle(Color.favoriteStar)
                    Text(fmt(u.fromKmh(v))).foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(key, modifiers: [])
            .help(t("Auf \(fmt(u.fromKmh(v))) \(unit) stellen (Taste \(i + 1))",
                    "Set to \(fmt(u.fromKmh(v))) \(unit) (key \(i + 1))"))
            .contextMenu {
                Button(t("Aktuelle Geschwindigkeit hier speichern (\(fmt(u.fromKmh(tm.targetSpeed))) \(unit))",
                         "Save current speed here (\(fmt(u.fromKmh(tm.targetSpeed))) \(unit))")) { tm.saveFavorite(i) }
                Button(t("Löschen", "Clear"), role: .destructive) { tm.clearFavorite(i) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(t("Favorit \(i + 1)", "Favorite \(i + 1)") + ": " + Speech.speed(kmh: v))
            .accessibilityHint(t("Stellt diese Geschwindigkeit ein. Taste \(i + 1).", "Sets this speed. Key \(i + 1)."))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tm.applyFavorite(i) }
            .accessibilityAction(named: t("Aktuelle Geschwindigkeit hier speichern", "Save current speed here")) { tm.saveFavorite(i) }
            .accessibilityAction(named: t("Löschen", "Clear")) { tm.clearFavorite(i) }
        } else {
            Button { tm.saveFavorite(i) } label: {
                HStack(spacing: 3) {
                    Image(systemName: "plus").imageScale(.small)
                    Text(t("Speichern", "Save"))
                }
                .font(.callout)
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .foregroundStyle(.secondary)
            .help(t("Aktuelle Zielgeschwindigkeit (\(fmt(u.fromKmh(tm.targetSpeed))) \(unit)) hier speichern",
                    "Save the current target speed (\(fmt(u.fromKmh(tm.targetSpeed))) \(unit)) here"))
            .accessibilityLabel(t("Favorit \(i + 1), leer", "Favorite \(i + 1), empty"))
            .accessibilityHint(t("Speichert die aktuelle Zielgeschwindigkeit, \(Speech.speed(kmh: tm.targetSpeed)).",
                                 "Saves the current target speed, \(Speech.speed(kmh: tm.targetSpeed))."))
        }
    }

    private var presets: [Double] {
        u.presets.filter { u.toKmh($0) >= tm.minSpeed - 0.01 && u.toKmh($0) <= tm.maxSpeed + 0.01 }
    }

    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 6) {
            if tm.connection == .unauthorized {
                bluetoothHelp
            } else if tm.connection == .bluetoothOff {
                Text(t("Bitte Bluetooth am Mac einschalten (Kontrollzentrum oben rechts).",
                       "Please turn on Bluetooth on your Mac (Control Center, top right)."))
                    .font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Text(t("Geräte", "Devices")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tm.connection == .scanning ? t("Suche …", "Searching …") : t("Suchen", "Search")) { tm.scan() }
                    .disabled(tm.connection == .scanning)
            }
            if tm.devices.isEmpty {
                Text(t("Laufband einschalten und PitPat-App am Handy schließen.", "Turn on the treadmill and close the PitPat app on your phone."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(tm.devices) { d in
                        Button { tm.connect(d.id) } label: {
                            HStack {
                                Text(d.likely ? "★ \(d.name)" : d.name).fontWeight(d.likely ? .semibold : .regular)
                                Spacer()
                                Text("\(d.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 3)
                        .accessibilityLabel(d.name + (d.likely ? ", " + t("vermutlich dein Laufband", "probably your treadmill") : ""))
                        .accessibilityHint(t("Verbinden", "Connect"))
                    }
                }
            }
            .frame(maxHeight: 180)
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button(t("Über", "About")) { open("about") }
                .buttonStyle(.link)
            Spacer()
            settingsMenu
            Button(t("Beenden", "Quit")) { quit() }
                .buttonStyle(.link)
                .keyboardShortcut("q")
        }
        .font(.caption)
    }

    private var bluetoothHelp: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t("WalkingPad braucht Zugriff auf Bluetooth, um das Laufband zu finden.",
                   "WalkingPad needs Bluetooth access to find your treadmill."))
                .font(.callout)
            Text(t("Öffne die Einstellungen und schalte WalkingPad ein. Danach die App neu starten.",
                   "Open Settings and switch WalkingPad on. Then restart the app."))
                .font(.caption).foregroundStyle(.secondary)
            Button(t("Bluetooth-Einstellungen öffnen", "Open Bluetooth settings")) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    /// Stops a moving belt first and gives the write a moment to go out before quitting.
    private func quit() {
        let active = [.running, .countdown, .paused].contains(tm.status.state)
        tm.stopIfActive(reason: "quit")
        DispatchQueue.main.asyncAfter(deadline: .now() + (active ? 0.5 : 0)) { NSApp.terminate(nil) }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }

    private var settingsMenu: some View {
        Menu {
            Picker(t("Sprache", "Language"), selection: $language) {
                Text(t("Systemsprache", "System language")).tag(AppLanguage.system.rawValue)
                Text("Deutsch").tag(AppLanguage.de.rawValue)
                Text("English").tag(AppLanguage.en.rawValue)
            }
            .pickerStyle(.inline)
            Divider()
            Picker(t("Einheit", "Units"), selection: $speedUnit) {
                Text(t("Automatisch (\(SpeedUnit.autoResolved.speedLabel))", "Automatic (\(SpeedUnit.autoResolved.speedLabel))"))
                    .tag(SpeedUnit.auto.rawValue)
                Text("km/h").tag(SpeedUnit.kmh.rawValue)
                Text("mph").tag(SpeedUnit.mph.rawValue)
            }
            .pickerStyle(.inline)
            Divider()
            Toggle(t("Bei Anmeldung starten", "Open at login"), isOn: Binding(
                get: { SMAppService.mainApp.status == .enabled },
                set: { on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        tm.log("Login item error: \(error.localizedDescription)")
                    }
                }))
            Divider()
            Button(t("Log anzeigen", "Show log")) { open("log") }
            Button(t("Anleitung & Hilfe", "Guide & help")) {
                NSWorkspace.shared.open(URL(string: "https://github.com/el-drifto/superun-walkingpad-mac/blob/main/INSTALL.md")!)
            }
            Divider()
            if tm.isConnected {
                Button(t("Trennen", "Disconnect")) { tm.disconnect() }
            }
            Button(t("Gerät vergessen", "Forget device")) { tm.forgetDevice() }
        } label: {
            Image(systemName: "gearshape")
                .accessibilityLabel(t("Einstellungen", "Settings"))
        }
        .accessibilityLabel(t("Einstellungen", "Settings"))
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(t("Einstellungen", "Settings"))
    }

    private func timeString(_ s: Int) -> String {
        String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}

struct AboutView: View {
    @AppStorage(AppLanguage.storageKey) private var language = "system"

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "–"
        let b = info?["CFBundleVersion"] as? String ?? "–"
        return "Version \(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            VStack(spacing: 4) {
                Text("WalkingPad").font(.title.weight(.semibold))
                Text(version).font(.callout).foregroundStyle(.secondary)
            }
            Text(t("Steuert Superun- und PitPat-Laufbänder per Bluetooth direkt aus der Menüleiste.", "Controls Superun and PitPat walking pads over Bluetooth, right from the menu bar."))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            VStack(spacing: 6) {
                Text(t("Entwickelt von Benjamin Szturmaj", "Developed by Benjamin Szturmaj")).font(.callout.weight(.medium))
                Link("benjamin@szturmaj.de", destination: URL(string: "mailto:benjamin@szturmaj.de")!)
                Link("www.szturmaj.de", destination: URL(string: "https://www.szturmaj.de")!)
            }

            Divider()

            VStack(spacing: 4) {
                Text(t("Protokoll basiert auf der Arbeit von", "Protocol based on the work of")).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Link("peteh/pacekeeper", destination: URL(string: "https://github.com/peteh/pacekeeper")!)
                    Link("hdxsfbr/walkingpad", destination: URL(string: "https://github.com/hdxsfbr/walkingpad")!)
                }
                .font(.caption)
                Text(t("Lizenz: GPL-3.0 · Inoffizielles Projekt, nicht verbunden mit Superun, PitPat oder KingSmith.", "License: GPL-3.0 · Unofficial project, not affiliated with Superun, PitPat or KingSmith."))
                    .font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(width: 360)
        .id(language)
    }
}

struct LogView: View {
    @EnvironmentObject var tm: TreadmillManager
    @AppStorage("verboseLog") private var verbose = false
    @AppStorage(AppLanguage.storageKey) private var language = "system"

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Toggle(t("Alle Statuspakete loggen", "Log all status packets"), isOn: $verbose)
                Spacer()
                Button(t("Kopieren", "Copy")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(tm.logLines.map(\.text).joined(separator: "\n"), forType: .string)
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(tm.logLines) { line in
                            Text(line.text).font(.system(.caption, design: .monospaced)).textSelection(.enabled).id(line.id)
                        }
                    }
                }
                .onChange(of: tm.logLines.last?.id) { _, id in
                    if let id { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
        }
        .padding()
        .frame(minWidth: 600, minHeight: 400)
    }
}

// MARK: - Button styles with fixed, high-contrast colors (readable in light and dark mode)

extension Color {
    static let startGreen = Color(red: 0x15 / 255, green: 0x80 / 255, blue: 0x3D / 255)
    static let pauseOrange = Color(red: 0xC2 / 255, green: 0x41 / 255, blue: 0x0C / 255)
    static let cancelSlate = Color(red: 0x64 / 255, green: 0x74 / 255, blue: 0x8B / 255)
    static let favoriteStar = Color(red: 0xE0 / 255, green: 0x9F / 255, blue: 0x00 / 255)
}

/// Filled button: white bold text on a solid color.
struct SolidButtonStyle: ButtonStyle {
    let fill: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(fill.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 9))
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}

/// Secondary button: primary text on a subtle fill with an outline.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.25)))
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}
