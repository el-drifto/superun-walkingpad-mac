import CoreBluetooth
import Foundation

// MARK: - Shared model

enum BeltState: String {
    case unknown, stopped, countdown, running, paused

    var label: String {
        switch self {
        case .unknown: return "–"
        case .stopped: return t("Gestoppt", "Stopped")
        case .countdown: return "Countdown"
        case .running: return t("Läuft", "Running")
        case .paused: return t("Pausiert", "Paused")
        }
    }
}

struct TreadmillStatus {
    var state: BeltState = .unknown
    var speed: Double = 0          // current belt speed (km/h, or mph if unitIsMph)
    var targetSpeed: Double = 0
    var maxSpeed: Double?
    var distanceKm: Double?
    var steps: Int?
    var calories: Int?
    var durationSec: Int?
    var unitIsMph = false
}

/// One wire protocol a treadmill might speak.
protocol TreadmillProtocol: AnyObject {
    var name: String { get }
    var serviceUUID: CBUUID { get }
    var writeUUID: CBUUID { get }
    var notifyUUIDs: [CBUUID] { get }
    var writeType: CBCharacteristicWriteType { get }
    /// Interval for keepalive packets, nil if not needed.
    var keepaliveInterval: TimeInterval? { get }

    func initPackets() -> [Data]
    func keepalive() -> Data?
    func start(speedKmh: Double) -> [Data]
    func setSpeed(_ kmh: Double) -> [Data]
    func pause(currentKmh: Double) -> [Data]
    func stop() -> [Data]
    func parse(_ data: Data, from uuid: CBUUID) -> TreadmillStatus?
}

extension TreadmillProtocol {
    func initPackets() -> [Data] { [] }
    func keepalive() -> Data? { nil }
}

private func u16be(_ d: [UInt8], _ i: Int) -> Int { Int(d[i]) << 8 | Int(d[i + 1]) }
private func u32be(_ d: [UInt8], _ i: Int) -> Int {
    Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3])
}
private func u16le(_ d: [UInt8], _ i: Int) -> Int { Int(d[i]) | Int(d[i + 1]) << 8 }
private func u24le(_ d: [UInt8], _ i: Int) -> Int { Int(d[i]) | Int(d[i + 1]) << 8 | Int(d[i + 2]) << 16 }

// MARK: - PitPat inner packet (shared by both PitPat variants)

/// 23-byte PitPat control packet: 6A 17 .. speed mode incline weight 00 op userId(8) xor 43
private func pitpatPacket(speedRaw: Int, mode: UInt8, op: UInt8, weight: UInt8, userId: [UInt8]) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: 23)
    p[0] = 0x6A
    p[1] = 0x17
    let s = max(0, min(speedRaw, 0xFFFF))
    p[6] = UInt8(s >> 8)
    p[7] = UInt8(s & 0xFF)
    p[8] = mode
    p[9] = 0          // incline
    p[10] = weight
    p[11] = 0
    p[12] = op
    for i in 0..<8 { p[13 + i] = userId[i] }
    var x: UInt8 = 0
    for i in 1...20 { x ^= p[i] }
    p[21] = x
    p[22] = 0x43
    return p
}

/// PitPat status (offsets relative to the inner packet), speeds in 1/1000 km/h.
private func parsePitpatStatus(_ d: [UInt8]) -> TreadmillStatus? {
    guard d.count >= 29 else { return nil }
    var st = TreadmillStatus()
    st.speed = Double(u16be(d, 3)) / 1000
    st.targetSpeed = Double(u16be(d, 5)) / 1000
    st.distanceKm = Double(u32be(d, 7)) / 1000
    st.steps = u32be(d, 14)
    st.calories = u16be(d, 18)
    st.durationSec = u32be(d, 20) / 1000
    let flags = d[26]
    st.unitIsMph = flags & 0x80 != 0
    switch flags & 0x18 {
    case 0x18: st.state = .countdown
    case 0x08: st.state = .running
    case 0x10: st.state = .paused
    default: st.state = .stopped
    }
    let mx = Double(u16be(d, 27)) / 1000
    if mx > 0.5 && mx < 30 { st.maxSpeed = mx }
    return st
}

private func kmhRaw(_ kmh: Double) -> Int { Int((kmh * 1000).rounded()) }

// MARK: - Variant A: service FBA0 (Superun BA06-B1 / PitPat-T01, per peteh/pacekeeper)

final class PitPatFBA0: TreadmillProtocol {
    let name = "PitPat (FBA0)"
    let serviceUUID = CBUUID(string: "FBA0")
    let writeUUID = CBUUID(string: "FBA1")
    let notifyUUIDs = [CBUUID(string: "FBA2")]
    let writeType: CBCharacteristicWriteType = .withResponse
    let keepaliveInterval: TimeInterval? = nil

    // 58965456623 as 8 bytes big-endian
    private let userId: [UInt8] = {
        let v: UInt64 = 58_965_456_623
        return (0..<8).map { UInt8((v >> (56 - UInt64($0) * 8)) & 0xFF) }
    }()

    private func pkt(_ op: UInt8, _ kmh: Double) -> Data {
        let raw = kmhRaw(kmh)
        return Data(pitpatPacket(speedRaw: raw, mode: raw != 0 ? 5 : 1, op: op, weight: 80, userId: userId))
    }

    func start(speedKmh: Double) -> [Data] { [pkt(4, 0)] }
    func setSpeed(_ kmh: Double) -> [Data] { [pkt(4, kmh)] }
    func pause(currentKmh: Double) -> [Data] { [pkt(2, 0)] }
    func stop() -> [Data] { [pkt(0, 0)] }

    func parse(_ data: Data, from uuid: CBUUID) -> TreadmillStatus? {
        let d = [UInt8](data)
        guard d.first == 0x66 else { return nil }   // status packets start with 66 35; ignore other replies
        return parsePitpatStatus(d)
    }
}

// MARK: - Variant B: service FFFF (PITPAT-T01, per hdxsfbr/walkingpad)

final class PitPatFFFF: TreadmillProtocol {
    let name = "PitPat (FFFF)"
    let serviceUUID = CBUUID(string: "FFFF")
    let writeUUID = CBUUID(string: "FF01")
    let notifyUUIDs = [CBUUID(string: "FF02")]
    let writeType: CBCharacteristicWriteType = .withoutResponse
    let keepaliveInterval: TimeInterval? = 0.2

    private var seq: UInt8 = 0
    private let userId: [UInt8] = [0, 0, 0, 0, 0x00, 0x0C, 0x55, 0x70]

    private func wrap(_ inner: [UInt8]) -> Data {
        let out: [UInt8] = [0x4D, 0x00, seq, UInt8(inner.count)] + inner
        seq &+= 1
        return Data(out)
    }

    private func pkt(op: UInt8, mode: UInt8, kmh: Double, id: [UInt8]? = nil) -> Data {
        wrap(pitpatPacket(speedRaw: kmhRaw(kmh), mode: mode, op: op, weight: 0x58, userId: id ?? userId))
    }

    func keepalive() -> Data? { wrap([0x6A, 0x05, 0xFD, 0xF8, 0x43]) }
    func start(speedKmh: Double) -> [Data] { [pkt(op: 0x0C, mode: 0x05, kmh: speedKmh)] }
    func setSpeed(_ kmh: Double) -> [Data] { [pkt(op: 0x0C, mode: 0x01, kmh: kmh)] }
    func pause(currentKmh: Double) -> [Data] { [pkt(op: 0x0A, mode: 0x05, kmh: currentKmh)] }
    func stop() -> [Data] { [pkt(op: 0x08, mode: 0x05, kmh: 0, id: [UInt8](repeating: 0, count: 8))] }

    func parse(_ data: Data, from uuid: CBUUID) -> TreadmillStatus? {
        var d = [UInt8](data)
        if d.first == 0x4D && d.count > 4 { d.removeFirst(4) }
        return parsePitpatStatus(d)
    }
}

// MARK: - Variant C: Bluetooth FTMS (0x1826)

final class FTMSProtocol: TreadmillProtocol {
    let name = "FTMS"
    let serviceUUID = CBUUID(string: "1826")
    let writeUUID = CBUUID(string: "2AD9")         // Fitness Machine Control Point
    static let treadmillData = CBUUID(string: "2ACD")
    static let machineStatus = CBUUID(string: "2ADA")
    let notifyUUIDs = [CBUUID(string: "2ACD"), CBUUID(string: "2AD9"), CBUUID(string: "2ADA")]
    let writeType: CBCharacteristicWriteType = .withResponse
    let keepaliveInterval: TimeInterval? = nil

    private var lastState: BeltState = .unknown

    private func speedCmd(_ kmh: Double) -> Data {
        let v = UInt16(max(0, min(kmh * 100, 65535)).rounded())
        return Data([0x02, UInt8(v & 0xFF), UInt8(v >> 8)])
    }

    func initPackets() -> [Data] { [Data([0x00])] }   // Request Control
    func start(speedKmh: Double) -> [Data] { [Data([0x00]), Data([0x07])] }
    func setSpeed(_ kmh: Double) -> [Data] { [speedCmd(kmh)] }
    func pause(currentKmh: Double) -> [Data] { [Data([0x08, 0x02])] }
    func stop() -> [Data] { [Data([0x08, 0x01])] }

    func parse(_ data: Data, from uuid: CBUUID) -> TreadmillStatus? {
        let d = [UInt8](data)
        if uuid == FTMSProtocol.machineStatus, let op = d.first {
            switch op {
            case 0x02: lastState = .stopped
            case 0x04: lastState = .running
            default: break
            }
            return nil
        }
        guard uuid == FTMSProtocol.treadmillData, d.count >= 2 else { return nil }
        let flags = u16le(d, 0)
        var i = 2
        var st = TreadmillStatus()
        func has(_ n: Int) -> Bool { i + n <= d.count }
        if flags & 0x0001 == 0, has(2) { st.speed = Double(u16le(d, i)) / 100; i += 2 }
        if flags & 0x0002 != 0 { i += 2 }                                    // avg speed
        if flags & 0x0004 != 0, has(3) { st.distanceKm = Double(u24le(d, i)) / 1000; i += 3 }
        if flags & 0x0008 != 0 { i += 4 }                                    // incline + ramp
        if flags & 0x0010 != 0 { i += 4 }                                    // elevation gain
        if flags & 0x0020 != 0 { i += 1 }                                    // inst pace
        if flags & 0x0040 != 0 { i += 1 }                                    // avg pace
        if flags & 0x0080 != 0, has(5) { st.calories = u16le(d, i); i += 5 }
        if flags & 0x0100 != 0 { i += 1 }                                    // heart rate
        if flags & 0x0200 != 0 { i += 1 }                                    // MET
        if flags & 0x0400 != 0, has(2) { st.durationSec = u16le(d, i); i += 2 }
        st.state = st.speed > 0 ? .running : (lastState == .unknown ? .stopped : lastState)
        if st.speed > 0 { lastState = .running }
        st.targetSpeed = st.speed
        return st
    }
}

let allProtocols: [() -> TreadmillProtocol] = [{ PitPatFBA0() }, { PitPatFFFF() }, { FTMSProtocol() }]
