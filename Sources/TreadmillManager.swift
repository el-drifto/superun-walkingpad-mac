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

struct LogLine: Identifiable {
    let id: Int
    let text: String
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
    @Published var logLines: [LogLine] = []
    private var logCounter = 0

    let minSpeed = 1.5   // BA10-B belt does not go below 1.5 km/h (verified)
    /// Never below minSpeed + 0.5, so the slider range can't become invalid (crash).
    var maxSpeed: Double { max(status.maxSpeed ?? 6.0, minSpeed + 0.5) }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var proto: TreadmillProtocol?
    private var writeChar: CBCharacteristic?
    private var keepaliveTimer: Timer?
    /// After Start: set the current target speed once the belt runs (read at that moment,
    /// so changes made during the countdown are not lost).
    private var applyTargetWhenRunning = false
    /// Outgoing packets not yet written; Stop/Pause cancel them so nothing overtakes a Stop.
    private var pendingWrites: [DispatchWorkItem] = []
    /// The treadmill's own unit setting (from status); outgoing speeds must use it.
    private var deviceUsesMph = false
    /// Set when the user cancels during the countdown: the pad ignores pause there,
    /// so we send stop and stop again if the belt starts anyway.
    private var cancelRequestedAt: Date?
    /// Announce via VoiceOver once the belt reaches the requested speed.
    private var awaitingTargetAnnouncement = false
    private var userDisconnected = false
    private var scanGeneration = 0
    private var lastStatusAt: Date?
    private var watchdog: Timer?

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
        // Safety: don't leave the belt running unattended when the Mac sleeps or the app quits.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stopIfActive(reason: "system sleep")
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stopIfActive(reason: "quit")
        }
    }

    // MARK: Logging

    private static let timestampFormatter = ISO8601DateFormatter()

    func log(_ msg: String) {
        rotateLogIfNeeded()
        let ts = Self.timestampFormatter.string(from: Date())
        let line = "\(ts) \(msg)"
        logCounter += 1
        logLines.append(LogLine(id: logCounter, text: line))
        if logLines.count > 300 { logLines.removeFirst(logLines.count - 300) }
        if let h = try? FileHandle(forWritingTo: logURL) {
            h.seekToEndOfFile(); h.write((line + "\n").data(using: .utf8)!); try? h.close()
        } else {
            try? (line + "\n").write(to: logURL, atomically: true, encoding: .utf8)
        }
    }

    /// Keeps the log file below ~2 MB (one previous file is kept as .old).
    private func rotateLogIfNeeded() {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: logURL.path))?[.size] as? Int,
              size > 2_000_000 else { return }
        let old = logURL.appendingPathExtension("old")
        try? FileManager.default.removeItem(at: old)
        try? FileManager.default.moveItem(at: logURL, to: old)
    }

    // MARK: Public API

    func scan() {
        guard central.state == .poweredOn else { return }
        devices = []
        connection = .scanning
        log("Scan started")
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        scanGeneration += 1
        let generation = scanGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.scanGeneration == generation, self.connection == .scanning else { return }
            self.central.stopScan()
            self.connection = .idle
            self.log("Scan finished, \(self.devices.count) devices")
        }
    }

    func connect(_ id: UUID) {
        guard let p = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        central.stopScan()
        if let old = peripheral, old !== p {
            // Never keep two connections: a late connect of the old device would mix up the state.
            old.delegate = nil
            central.cancelPeripheralConnection(old)
            resetConnection()
        }
        userDisconnected = false
        peripheral = p
        p.delegate = self
        connection = .connecting(displayName(for: p))
        log("Connecting to \(p.name ?? "?") \(id)")
        central.connect(p)
    }

    func disconnect() {
        let stopSent = stopIfActive(reason: "disconnect")
        userDisconnected = true
        if let p = peripheral {
            // Give a just-sent Stop time to reach the treadmill before dropping the link.
            DispatchQueue.main.asyncAfter(deadline: .now() + (stopSent ? 0.5 : 0)) { [weak self] in
                self?.central.cancelPeripheralConnection(p)
            }
        }
        if !isConnected {
            // A pending connect may not report a disconnect; don't stay in "Connecting …".
            resetConnection()
            connection = .idle
        }
    }

    private func displayName(for p: CBPeripheral) -> String {
        UserDefaults.standard.string(forKey: "deviceName") ?? p.name ?? t("Laufband", "Treadmill")
    }

    /// Stops the belt if it is moving or about to move (used on quit and system sleep).
    @discardableResult
    func stopIfActive(reason: String) -> Bool {
        guard isConnected, [.running, .countdown, .paused].contains(status.state), let proto,
              let p = peripheral, let c = writeChar else { return false }
        cancelPendingWrites()
        log("⏹ Stop (\(reason))")
        // Write immediately (no asyncAfter) – the app may be about to quit or sleep.
        for pkt in proto.stop() { p.writeValue(pkt, for: c, type: proto.writeType == .withoutResponse ? .withoutResponse : .withResponse) }
        return true
    }

    func forgetDevice() {
        disconnect()
        savedDeviceID = nil
        UserDefaults.standard.removeObject(forKey: "deviceName")
    }

    var isConnected: Bool { if case .connected = connection { return true }; return false }

    func start() {
        guard let proto else { return }
        guard status.state != .unknown else { log("Start ignored – treadmill state unknown"); return }
        targetSpeed = clamp(targetSpeed)
        log("▶︎ Start (target \(fmt(targetSpeed)) km/h)")
        cancelRequestedAt = nil
        applyTargetWhenRunning = true
        send(proto.start(speedKmh: deviceSpeed(targetSpeed)))
    }

    func pause() {
        guard let proto else { return }
        applyTargetWhenRunning = false
        cancelPendingWrites()
        if status.state == .countdown {
            log("⏸ Pause during countdown → cancel")
            cancelCountdown()
            return
        }
        log("⏸ Pause")
        send(proto.pause(currentKmh: deviceSpeed(status.speed)))
    }

    func stop() {
        guard let proto else { return }
        applyTargetWhenRunning = false
        cancelPendingWrites()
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
        let v = clamp(kmh)
        targetSpeed = v
        guard let proto, status.state == .running else { return }
        log("Speed → \(String(format: "%.2f", v)) km/h")
        awaitingTargetAnnouncement = true
        send(proto.setSpeed(deviceSpeed(v)))
    }

    private func clamp(_ kmh: Double) -> Double {
        (min(max(kmh, minSpeed), maxSpeed) * 100).rounded() / 100
    }

    /// km/h → the unit the treadmill itself is set to.
    private func deviceSpeed(_ kmh: Double) -> Double {
        deviceUsesMph ? kmh / SpeedUnit.kmPerMile : kmh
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
            var item: DispatchWorkItem!
            item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingWrites.removeAll { $0 === item }
                guard self.peripheral === p, self.writeChar === c, p.state == .connected else { return }
                p.writeValue(pkt, for: c, type: type)
                self.log("→ \(pkt.hex)")
            }
            pendingWrites.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.15, execute: item)
        }
    }

    private func cancelPendingWrites() {
        if !pendingWrites.isEmpty { log("Dropped \(pendingWrites.count) queued packet(s)") }
        pendingWrites.forEach { $0.cancel() }
        pendingWrites.removeAll()
    }

    private func startKeepalive() {
        keepaliveTimer?.invalidate()
        guard let interval = proto?.keepaliveInterval else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self, let p = self.peripheral, let c = self.writeChar, let ka = self.proto?.keepalive() else { return }
            p.writeValue(ka, for: c, type: .withoutResponse)
        }
        RunLoop.main.add(timer, forMode: .common)   // keep running while menus or sliders are tracked
        keepaliveTimer = timer
    }

    /// Marks the state as unknown when the treadmill stops sending status (stale connection).
    private func startWatchdog() {
        watchdog?.invalidate()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, self.isConnected, let last = self.lastStatusAt,
                  Date().timeIntervalSince(last) > 6, self.status.state != .unknown else { return }
            self.log("⚠︎ No status for 6 s")
            self.status.state = .unknown
        }
        RunLoop.main.add(timer, forMode: .common)
        watchdog = timer
    }

    private func resetConnection() {
        keepaliveTimer?.invalidate()
        keepaliveTimer = nil
        watchdog?.invalidate()
        watchdog = nil
        lastStatusAt = nil
        applyTargetWhenRunning = false
        pendingWrites.forEach { $0.cancel() }
        pendingWrites.removeAll()
        cancelRequestedAt = nil
        writeChar = nil
        proto = nil
        protocolName = "–"
        status = TreadmillStatus()
    }

    private func handleStatus(_ raw: TreadmillStatus) {
        var st = raw
        deviceUsesMph = st.unitIsMph
        if st.unitIsMph {
            // Normalize to km/h internally; the UI converts for display.
            let k = SpeedUnit.kmPerMile
            st.speed *= k; st.targetSpeed *= k
            st.maxSpeed = st.maxSpeed.map { $0 * k }
            st.distanceKm = st.distanceKm.map { $0 * k }
            st.unitIsMph = false
        }
        lastStatusAt = Date()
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
        if st.state == .running, applyTargetWhenRunning {
            applyTargetWhenRunning = false
            let wanted = clamp(targetSpeed)
            if abs(st.targetSpeed - wanted) > 0.05, let proto {
                log("Setting start speed \(fmt(wanted)) km/h")
                send(proto.setSpeed(deviceSpeed(wanted)))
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
        // FFFF is a common generic vendor UUID, so only FBA0 identifies a PitPat pad for sure.
        let pitpatService = services.contains(CBUUID(string: "FBA0"))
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
        let surelyTreadmill = pitpatService || ["pitpat", "superun"].contains(where: { name.lowercased().contains($0) })
        if surelyTreadmill, savedDeviceID == nil, connection == .scanning {
            connect(p.identifier)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard p === peripheral else { central.cancelPeripheralConnection(p); return }
        log("Connected, discovering services …")
        p.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p === peripheral else { return }
        log("Connection failed: \(error?.localizedDescription ?? "?")")
        connection = .idle
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p === peripheral else { return }
        log("Disconnected \(error?.localizedDescription ?? "")")
        resetConnection()
        connection = .idle
        if !userDisconnected {
            // Try to reconnect (pending connect never times out on CoreBluetooth)
            connection = .connecting(displayName(for: p))
            central.connect(p)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension TreadmillManager: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === peripheral else { return }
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
        if proto == nil {
            log("⚠︎ No known protocol found – disconnecting")
            userDisconnected = true
            central.cancelPeripheralConnection(p)
            connection = .idle
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard p === peripheral else { return }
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
            if proto is PitPatFBA0,
               let saved = UserDefaults.standard.string(forKey: "deviceName"),
               !["pitpat", "superun"].contains(where: { saved.lowercased().contains($0) }) {
                UserDefaults.standard.set("PitPat-T01", forKey: "deviceName")
            }
            connection = .connected(UserDefaults.standard.string(forKey: "deviceName") ?? p.name ?? t("Laufband", "Treadmill"))
            startKeepalive()
            startWatchdog()
            let initPkts = proto.initPackets()
            if !initPkts.isEmpty { send(initPkts) }
        } else {
            log("⚠︎ Write characteristic \(proto.writeUUID) missing")
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === peripheral, let data = c.value else { return }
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
