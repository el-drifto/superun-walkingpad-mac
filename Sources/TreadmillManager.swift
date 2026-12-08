import CoreBluetooth
import Foundation
import SwiftUI

enum ConnectionState: Equatable {
    case bluetoothOff
    case unauthorized
    case idle
    case scanning
    case connecting(String)
    case connected(String)

    var label: String {
        switch self {
        case .bluetoothOff: return t("Bluetooth ist aus", "Bluetooth is off")
        case .unauthorized: return t("Keine Bluetooth-Berechtigung", "No Bluetooth permission")
        case .idle: return t("Nicht verbunden", "Not connected")
        case .scanning: return t("Suche Laufband …", "Searching for treadmill …")
        case .connecting(let n): return t("Verbinde mit \(n) …", "Connecting to \(n) …")
        case .connected(let n): return t("Verbunden: \(n)", "Connected: \(n)")
        }
    }
}

struct FoundDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
    let likely: Bool
}

final class TreadmillManager: NSObject, ObservableObject {
    @Published var connection: ConnectionState = .idle {
        didSet { announceConnection(from: oldValue) }
    }
    @Published var status = TreadmillStatus()
    @Published var targetSpeed: Double = (UserDefaults.standard.object(forKey: "targetSpeed") as? Double).map { max($0, 1.5) } ?? 3.0 {
        didSet { UserDefaults.standard.set(targetSpeed, forKey: "targetSpeed") }
    }
    @Published var devices: [FoundDevice] = []
    /// Three user-defined favorite speeds in km/h (nil = empty slot).
    @Published var favorites: [Double?] = TreadmillManager.loadFavorites() {
        didSet { UserDefaults.standard.set(favorites.map { $0 ?? -1 }, forKey: "favorites") }
    }
    @Published var protocolName: String = "–"
    @Published var logLines: [String] = []

    let minSpeed = 1.5   // BA10-B belt does not go below 1.5 km/h (verified)
    var maxSpeed: Double { status.maxSpeed ?? 6.0 }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var proto: TreadmillProtocol?
    private var writeChar: CBCharacteristic?
    private var keepaliveTimer: Timer?
    private var pendingSpeedAfterStart: Double?
    /// Set when the user cancels during the countdown: the pad ignores pause there,
    /// so we send stop and stop again if the belt starts anyway.
    private var cancelRequestedAt: Date?
    /// Announce via VoiceOver once the belt reaches the requested speed.
    private var awaitingTargetAnnouncement = false
    private var userDisconnected = false

    private let logURL: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("WalkingPadController.log")
    }()

    private static let nameHints = ["pitpat", "superun", "walk", "ba10", "treadmill", "ks-", "fs-"]
    private static let serviceHints = ["FBA0", "FFFF", "1826"].map { CBUUID(string: $0) }

    private var savedDeviceID: UUID? {
        get { UserDefaults.standard.string(forKey: "deviceID").flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "deviceID") }
    }

    override init() {
        super.init()
        log("App started")
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: Logging

    func log(_ msg: String) {
        let ts = ISO8601DateFormatter().string(from: Date())
        let line = "\(ts) \(msg)"
        logLines.append(line)
        if logLines.count > 300 { logLines.removeFirst(logLines.count - 300) }
        if let h = try? FileHandle(forWritingTo: logURL) {
            h.seekToEndOfFile(); h.write((line + "\n").data(using: .utf8)!); try? h.close()
        } else {
            try? (line + "\n").write(to: logURL, atomically: true, encoding: .utf8)
        }
    }

    // MARK: Public API

    func scan() {
        guard central.state == .poweredOn else { return }
        devices = []
        connection = .scanning
        log("Scan started")
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.connection == .scanning else { return }
            self.central.stopScan()
            self.connection = .idle
            self.log("Scan finished, \(self.devices.count) devices")
        }
    }

    func connect(_ id: UUID) {
        guard let p = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        central.stopScan()
        userDisconnected = false
        peripheral = p
        p.delegate = self
        connection = .connecting(UserDefaults.standard.string(forKey: "deviceName") ?? p.name ?? t("Laufband", "Treadmill"))
        log("Connecting to \(p.name ?? "?") \(id)")
        central.connect(p)
    }

    func disconnect() {
        userDisconnected = true
        if let p = peripheral { central.cancelPeripheralConnection(p) }
    }

    func forgetDevice() {
        disconnect()
        savedDeviceID = nil
    }

    var isConnected: Bool { if case .connected = connection { return true }; return false }

    func start() {
        guard let proto else { return }
        log("▶︎ Start (target \(fmt(targetSpeed)) km/h)")
        pendingSpeedAfterStart = targetSpeed
        send(proto.start(speedKmh: targetSpeed))
    }

    func pause() {
        guard let proto else { return }
        pendingSpeedAfterStart = nil
        if status.state == .countdown {
            log("⏸ Pause during countdown → cancel")
            cancelCountdown()
            return
        }
        log("⏸ Pause")
        send(proto.pause(currentKmh: status.speed))
    }

    func stop() {
        guard let proto else { return }
        pendingSpeedAfterStart = nil
        if status.state == .countdown { cancelRequestedAt = Date() }
        log("⏹ Stop")
        send(proto.stop())
    }

    private func cancelCountdown() {
        guard let proto else { return }
        cancelRequestedAt = Date()
        send(proto.stop())
    }

    func applySpeed(_ kmh: Double) {
        let v = (min(max(kmh, minSpeed), maxSpeed) * 100).rounded() / 100
        targetSpeed = v
        guard let proto, status.state == .running else { return }
        log("Speed → \(String(format: "%.2f", v)) km/h")
        awaitingTargetAnnouncement = true
        send(proto.setSpeed(v))
    }

    /// Steps the target by `delta` in the given display unit and snaps to that unit's grid.
    static let favoriteCount = 3

    private static func loadFavorites() -> [Double?] {
        let raw = UserDefaults.standard.array(forKey: "favorites") as? [Double] ?? []
        return (0..<favoriteCount).map { i in i < raw.count && raw[i] > 0 ? raw[i] : nil }
    }

    /// Stores the current target speed in favorite slot `i`.
    func saveFavorite(_ i: Int) {
        guard favorites.indices.contains(i) else { return }
        favorites[i] = (targetSpeed * 100).rounded() / 100
        log("Favorite \(i + 1) = \(String(format: "%.2f", targetSpeed)) km/h")
    }

    func clearFavorite(_ i: Int) {
        guard favorites.indices.contains(i) else { return }
        favorites[i] = nil
    }

    func applyFavorite(_ i: Int) {
        guard favorites.indices.contains(i), let v = favorites[i] else { return }
        applySpeed(v)
    }

    // MARK: VoiceOver announcements

    private func announceState(_ state: BeltState, from prev: BeltState) {
        guard prev != .unknown else { return }   // no announcement for the first status after connecting
        switch state {
        case .countdown:
            Speech.announce(t("Countdown. Das Band startet gleich.", "Countdown. The belt is about to start."))
        case .running:
            awaitingTargetAnnouncement = true
            Speech.announce(t("Band läuft. Ziel", "Belt running. Target") + " " + Speech.speed(kmh: targetSpeed))
        case .paused:
            awaitingTargetAnnouncement = false
            Speech.announce(t("Pausiert", "Paused"))
        case .stopped:
            awaitingTargetAnnouncement = false
            Speech.announce(t("Gestoppt", "Stopped"))
        case .unknown:
            break
        }
    }

    private func announceConnection(from old: ConnectionState) {
        guard old != connection else { return }
        switch connection {
        case .connected(let name):
            Speech.announce(t("Verbunden mit", "Connected to") + " " + name)
        case .idle where { if case .connected = old { return true }; return false }():
            Speech.announce(t("Verbindung zum Laufband getrennt", "Disconnected from treadmill"))
        case .unauthorized, .bluetoothOff:
            Speech.announce(connection.label)
        default:
            break
        }
    }

    func changeSpeed(by delta: Double, unit: SpeedUnit) {
        let shown = unit.fromKmh(targetSpeed)
        let snapped = ((shown + delta) / abs(delta)).rounded() * abs(delta)
        applySpeed(unit.toKmh(snapped))
    }

    func toggleStartPause() {
        status.state == .running || status.state == .countdown ? pause() : start()
    }

    // MARK: Internals

    private func send(_ packets: [Data]) {
        guard let p = peripheral, let c = writeChar, let proto else {
            log("Cannot send – not connected")
            return
        }
        var type = proto.writeType
        if type == .withoutResponse && !c.properties.contains(.writeWithoutResponse) { type = .withResponse }
        if type == .withResponse && !c.properties.contains(.write) { type = .withoutResponse }
        for (i, pkt) in packets.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.15) { [weak self] in
                p.writeValue(pkt, for: c, type: type)
                self?.log("→ \(pkt.hex)")
            }
        }
    }

    private func startKeepalive() {
        keepaliveTimer?.invalidate()
        guard let interval = proto?.keepaliveInterval else { return }
        keepaliveTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self, let p = self.peripheral, let c = self.writeChar, let ka = self.proto?.keepalive() else { return }
            p.writeValue(ka, for: c, type: .withoutResponse)
        }
    }

    private func resetConnection() {
        keepaliveTimer?.invalidate()
        keepaliveTimer = nil
        writeChar = nil
        proto = nil
        protocolName = "–"
        status = TreadmillStatus()
    }

    private func handleStatus(_ raw: TreadmillStatus) {
        var st = raw
        if st.unitIsMph {
            // Normalize to km/h internally; the UI converts for display.
            let k = SpeedUnit.kmPerMile
            st.speed *= k; st.targetSpeed *= k
            st.maxSpeed = st.maxSpeed.map { $0 * k }
            st.distanceKm = st.distanceKm.map { $0 * k }
            st.unitIsMph = false
        }
        let prev = status.state
        status = st
        if prev != st.state {
            log("Status: \(st.state.rawValue)")
            announceState(st.state, from: prev)
        }
        if awaitingTargetAnnouncement, st.state == .running, abs(st.speed - targetSpeed) < 0.06 {
            awaitingTargetAnnouncement = false
            Speech.announce(Speech.speed(kmh: st.speed) + " " + t("erreicht", "reached"))
        }
        if let t0 = cancelRequestedAt {
            if st.state == .stopped || Date().timeIntervalSince(t0) > 10 {
                cancelRequestedAt = nil
            } else if st.state == .running || st.state == .paused, let proto {
                // Countdown finished despite the cancel: stop right away.
                log("Belt started after cancel → stop")
                cancelRequestedAt = nil
                send(proto.stop())
            }
        }
        if st.state == .running, let pending = pendingSpeedAfterStart {
            pendingSpeedAfterStart = nil
            if abs(st.targetSpeed - pending) > 0.05, let proto {
                log("Setting start speed \(fmt(pending)) km/h")
                send(proto.setSpeed(pending))
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension TreadmillManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log("Bluetooth state: \(central.state.rawValue)")
        switch central.state {
        case .poweredOn:
            connection = .idle
            if let id = savedDeviceID, central.retrievePeripherals(withIdentifiers: [id]).first != nil {
                connect(id)
            } else {
                scan()
            }
        case .unauthorized: connection = .unauthorized
        default:
            connection = .bluetoothOff
            resetConnection()
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData adv: [String: Any], rssi RSSI: NSNumber) {
        var name = (adv[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        let services = (adv[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        // PitPat pads expose the Bluetooth chip's generic name (e.g. "Mindtree-HID") until the
        // scan response with the real name arrives; show something meaningful instead.
        let pitpatService = services.contains(CBUUID(string: "FBA0")) || services.contains(CBUUID(string: "FFFF"))
        if pitpatService && !["pitpat", "superun"].contains(where: { name.lowercased().contains($0) }) {
            name = "PitPat-T01"
        }
        let likely = Self.nameHints.contains { name.lowercased().contains($0) }
            || services.contains { Self.serviceHints.contains($0) }
        guard !name.isEmpty || likely else { return }
        peripherals[p.identifier] = p
        if !devices.contains(where: { $0.id == p.identifier }) {
            devices.append(FoundDevice(id: p.identifier, name: name.isEmpty ? t("Unbekannt", "Unknown") : name, rssi: RSSI.intValue, likely: likely))
            devices.sort { ($0.likely ? 1 : 0, $0.rssi) > ($1.likely ? 1 : 0, $1.rssi) }
            log("Found: \(name) rssi=\(RSSI) services=\(services.map(\.uuidString)) \(likely ? "★" : "")")
        }
        // Auto-connect to the first obvious match
        if likely, savedDeviceID == nil, connection == .scanning {
            connect(p.identifier)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        log("Connected, discovering services …")
        p.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        log("Connection failed: \(error?.localizedDescription ?? "?")")
        connection = .idle
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        log("Disconnected \(error?.localizedDescription ?? "")")
        resetConnection()
        connection = .idle
        if !userDisconnected {
            // Try to reconnect (pending connect never times out on CoreBluetooth)
            connection = .connecting(p.name ?? t("Laufband", "Treadmill"))
            central.connect(p)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension TreadmillManager: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        let services = p.services ?? []
        log("Services: \(services.map(\.uuid.uuidString))")
        for s in services { p.discoverCharacteristics(nil, for: s) }

        // Pick the first protocol whose service exists
        for make in allProtocols {
            let candidate = make()
            if services.contains(where: { $0.uuid == candidate.serviceUUID }) {
                proto = candidate
                protocolName = candidate.name
                log("Protocol: \(candidate.name)")
                break
            }
        }
        if proto == nil { log("⚠︎ No known protocol found – please check the log") }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            log("  [\(service.uuid.uuidString)] char \(c.uuid.uuidString) props=\(c.properties.rawValue)")
        }
        guard let proto, service.uuid == proto.serviceUUID else { return }
        for c in service.characteristics ?? [] {
            if c.uuid == proto.writeUUID { writeChar = c }
            if proto.notifyUUIDs.contains(c.uuid), c.properties.contains(.notify) || c.properties.contains(.indicate) {
                p.setNotifyValue(true, for: c)
            }
        }
        if writeChar != nil {
            savedDeviceID = p.identifier
            if let n = devices.first(where: { $0.id == p.identifier })?.name { UserDefaults.standard.set(n, forKey: "deviceName") }
            // Repair names saved by 1.0.0 (generic chip name instead of the treadmill's name)
            if proto is PitPatFBA0 || proto is PitPatFFFF,
               let saved = UserDefaults.standard.string(forKey: "deviceName"),
               !["pitpat", "superun"].contains(where: { saved.lowercased().contains($0) }) {
                UserDefaults.standard.set("PitPat-T01", forKey: "deviceName")
            }
            connection = .connected(UserDefaults.standard.string(forKey: "deviceName") ?? p.name ?? t("Laufband", "Treadmill"))
            startKeepalive()
            let initPkts = proto.initPackets()
            if !initPkts.isEmpty { send(initPkts) }
        } else {
            log("⚠︎ Write characteristic \(proto.writeUUID) missing")
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let data = c.value else { return }
        let parsed = proto?.parse(data, from: c.uuid)
        if UserDefaults.standard.bool(forKey: "verboseLog") || parsed == nil {
            log("← [\(c.uuid.uuidString)] \(data.hex)")
        }
        if let parsed { handleStatus(parsed) }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        if let error { log("Write error: \(error.localizedDescription)") }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        log("Notify \(c.uuid.uuidString): \(c.isNotifying ? "on" : "off") \(error?.localizedDescription ?? "")")
    }
}

extension Data {
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}

func fmt(_ v: Double) -> String { String(format: "%.1f", v) }
