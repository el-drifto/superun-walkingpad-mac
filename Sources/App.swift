import SwiftUI

@main
struct WalkingPadApp: App {
    @StateObject private var tm = TreadmillManager()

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

        Window("Über WalkingPad", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)

        Window("Laufband-Log", id: "log") {
            LogView().environmentObject(tm)
        }
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var tm: TreadmillManager
    var body: some View {
        if tm.status.state == .running {
            Text("🚶 \(fmt(tm.status.speed))")
        } else {
            Image(systemName: tm.isConnected ? "figure.walk" : "figure.walk.motion.trianglebadge.exclamationmark")
        }
    }
}

struct ControlView: View {
    @EnvironmentObject var tm: TreadmillManager
    @Environment(\.openWindow) private var openWindow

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
    }

    private var header: some View {
        HStack {
            Circle().fill(tm.isConnected ? Color.green : Color.orange).frame(width: 8, height: 8)
            Text(tm.connection.label).font(.subheadline)
            Spacer()
            if tm.isConnected {
                Text(tm.protocolName).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var unit: String { tm.status.unitIsMph ? "mph" : "km/h" }

    private var speedDisplay: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(fmt(tm.status.speed))
                .font(.system(size: 52, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(unit).foregroundStyle(.secondary)
            Spacer()
            Text(tm.status.state.rawValue)
                .font(.callout.weight(.medium))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(stateColor.opacity(0.18), in: Capsule())
                .foregroundStyle(stateColor)
        }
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
            stat("Zeit", tm.status.durationSec.map(timeString) ?? "–")
            stat("Strecke", tm.status.distanceKm.map { String(format: "%.2f km", $0) } ?? "–")
            stat("Schritte", tm.status.steps.map(String.init) ?? "–")
            stat("kcal", tm.status.calories.map(String.init) ?? "–")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.callout.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            let running = tm.status.state == .running || tm.status.state == .countdown
            Button {
                tm.toggleStartPause()
            } label: {
                Label(running ? "Pause" : "Start", systemImage: running ? "pause.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .keyboardShortcut(.space, modifiers: [])
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(running ? .orange : .green)

            Button(role: .destructive) {
                tm.stop()
            } label: {
                Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
            }
            .keyboardShortcut("s", modifiers: [])
            .controlSize(.large)
            .buttonStyle(.bordered)
        }
    }

    private var speedControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Zielgeschwindigkeit").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(fmt(tm.targetSpeed)) \(unit)").font(.caption.monospacedDigit())
            }
            HStack {
                Button { tm.changeSpeed(by: -0.5) } label: { Image(systemName: "minus") }
                    .keyboardShortcut(.downArrow, modifiers: [])
                Slider(value: Binding(get: { tm.targetSpeed }, set: { tm.targetSpeed = ($0 * 10).rounded() / 10 }),
                       in: tm.minSpeed...tm.maxSpeed) { editing in
                    if !editing { tm.applySpeed(tm.targetSpeed) }
                }
                Button { tm.changeSpeed(by: 0.5) } label: { Image(systemName: "plus") }
                    .keyboardShortcut(.upArrow, modifiers: [])
            }
            HStack {
                ForEach(presets, id: \.self) { v in
                    Button(fmt(v)) { tm.applySpeed(v) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var presets: [Double] {
        [2.0, 3.0, 4.0, 5.0, 6.0].filter { $0 <= tm.maxSpeed + 0.01 }
    }

    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Geräte").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tm.connection == .scanning ? "Suche …" : "Suchen") { tm.scan() }
                    .disabled(tm.connection == .scanning)
            }
            if tm.devices.isEmpty {
                Text("Laufband einschalten und PitPat-App am Handy schließen.")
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
                    }
                }
            }
            .frame(maxHeight: 180)
        }
    }

    private var footer: some View {
        HStack {
            Button("Log") { openWindow(id: "log"); NSApp.activate(ignoringOtherApps: true) }
            Button("Über") { openWindow(id: "about"); NSApp.activate(ignoringOtherApps: true) }
            if tm.isConnected { Button("Trennen") { tm.disconnect() } }
            Button("Gerät vergessen") { tm.forgetDevice() }
            Spacer()
            Button("Beenden") { NSApp.terminate(nil) }
        }
        .buttonStyle(.link)
        .font(.caption)
    }

    private func timeString(_ s: Int) -> String {
        String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}

struct AboutView: View {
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
            Text("Steuert Superun- und PitPat-Laufbänder per Bluetooth direkt aus der Menüleiste.")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            VStack(spacing: 6) {
                Text("Entwickelt von Benjamin Szturmaj").font(.callout.weight(.medium))
                Link("benjamin@szturmaj.de", destination: URL(string: "mailto:benjamin@szturmaj.de")!)
                Link("www.szturmaj.de", destination: URL(string: "https://www.szturmaj.de")!)
            }

            Divider()

            VStack(spacing: 4) {
                Text("Protokoll basiert auf der Arbeit von").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Link("peteh/pacekeeper", destination: URL(string: "https://github.com/peteh/pacekeeper")!)
                    Link("hdxsfbr/walkingpad", destination: URL(string: "https://github.com/hdxsfbr/walkingpad")!)
                }
                .font(.caption)
                Text("Lizenz: GPL-3.0 · Inoffizielles Projekt, nicht verbunden mit Superun, PitPat oder KingSmith.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(width: 360)
    }
}

struct LogView: View {
    @EnvironmentObject var tm: TreadmillManager
    @AppStorage("verboseLog") private var verbose = false

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Toggle("Alle Statuspakete loggen", isOn: $verbose)
                Spacer()
                Button("Kopieren") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(tm.logLines.joined(separator: "\n"), forType: .string)
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(tm.logLines.enumerated()), id: \.offset) { i, line in
                            Text(line).font(.system(.caption, design: .monospaced)).textSelection(.enabled).id(i)
                        }
                    }
                }
                .onChange(of: tm.logLines.count) { _, n in proxy.scrollTo(n - 1, anchor: .bottom) }
            }
        }
        .padding()
        .frame(minWidth: 600, minHeight: 400)
    }
}
