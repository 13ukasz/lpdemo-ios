@preconcurrency import CoreBluetooth
import Foundation
import SwiftUI

// MARK: - Service UUIDs

extension CBUUID {
    static let lpService = CBUUID(string: "A0B40000-C5A3-F393-E0A9-E50E24DCCA9E")
    static let lpConfig  = CBUUID(string: "A0B40001-C5A3-F393-E0A9-E50E24DCCA9E")
    static let lpControl = CBUUID(string: "A0B40002-C5A3-F393-E0A9-E50E24DCCA9E")
    static let lpStatus  = CBUUID(string: "A0B40003-C5A3-F393-E0A9-E50E24DCCA9E")
    static let lpData    = CBUUID(string: "A0B40004-C5A3-F393-E0A9-E50E24DCCA9E")
}

// MARK: - Data transfer type

enum DataTransferType: Sendable { case imu, env }

// MARK: - Sensor Configuration

struct SensorConfig: Equatable {
    var accel: Bool = true
    var gyro: Bool = true
    var temp: Bool = true
    var pressure: Bool = true
    var humidity: Bool = true
    var imuHz: Int = 100
    var envInterval: Int = 10

    var sensorMask: UInt8 {
        var m: UInt8 = 0
        if accel    { m |= 1 << 0 }
        if gyro     { m |= 1 << 1 }
        if temp     { m |= 1 << 2 }
        if pressure { m |= 1 << 3 }
        if humidity { m |= 1 << 4 }
        return m
    }

    func toBytes() -> Data {
        let hz = UInt16(clamping: imuHz)
        let interval = UInt16(clamping: envInterval)
        return Data([
            sensorMask,
            UInt8(hz & 0xFF),
            UInt8(hz >> 8),
            UInt8(interval & 0xFF),
            UInt8(interval >> 8),
        ])
    }

    var summary: String {
        var parts: [String] = []
        if imuHz > 0 { parts.append("IMU \(imuHz) Hz") }
        if envInterval > 0 { parts.append("ENV \(envInterval) s") }
        return parts.isEmpty ? "None" : parts.joined(separator: " · ")
    }
}

// MARK: - Board Status

enum BoardState: UInt8, Sendable {
    case idle = 0, capturing = 1, transferring = 2

    var label: String {
        switch self {
        case .idle:         return "IDLE"
        case .capturing:    return "CAPTURING"
        case .transferring: return "TRANSFERRING"
        }
    }

    var color: Color {
        switch self {
        case .idle:         return .gray
        case .capturing:    return .green
        case .transferring: return .blue
        }
    }
}

struct BoardStatus: Sendable {
    static let battUnavailableMv: UInt16 = 0xFFFF
    static let battUnavailableSoc: UInt8 = 0xFF

    var state: BoardState = .idle
    var imuCount: UInt16 = 0
    var envCount: UInt8 = 0
    var activeImuHz: UInt8 = 0
    var activeEnvInterval: UInt8 = 0
    var battMv: UInt16 = BoardStatus.battUnavailableMv
    var battSoc: UInt8 = BoardStatus.battUnavailableSoc

    var batteryAvailable: Bool {
        battMv != BoardStatus.battUnavailableMv && battSoc != BoardStatus.battUnavailableSoc
    }

    var batteryVoltageString: String {
        guard batteryAvailable else { return "—" }
        return String(format: "%.2f V", Double(battMv) / 1000.0)
    }

    var batterySocString: String {
        guard batteryAvailable else { return "—" }
        return "\(battSoc)%"
    }

    static func parse(_ d: Data) -> BoardStatus? {
        guard d.count >= 9 else { return nil }
        return BoardStatus(
            state: BoardState(rawValue: d[0]) ?? .idle,
            imuCount: leU16(d, 1),
            envCount: d[3],
            activeImuHz: d[4],
            activeEnvInterval: d[5],
            battMv: leU16(d, 6),
            battSoc: d[8]
        )
    }
}

// MARK: - IMU Sample (16 bytes LE)

struct IMUSample: Identifiable, Sendable {
    let id = UUID()
    let timestampMs: UInt32
    let ax: Int16   // mm/s²
    let ay: Int16
    let az: Int16
    let gx: Int16   // mrad/s
    let gy: Int16
    let gz: Int16

    var axG: Double  { Double(ax) / 1000.0 / 9.80665 }
    var ayG: Double  { Double(ay) / 1000.0 / 9.80665 }
    var azG: Double  { Double(az) / 1000.0 / 9.80665 }
    var gxDPS: Double { Double(gx) / 1000.0 * (180.0 / .pi) }
    var gyDPS: Double { Double(gy) / 1000.0 * (180.0 / .pi) }
    var gzDPS: Double { Double(gz) / 1000.0 * (180.0 / .pi) }

    static func parseAll(_ data: Data) -> [IMUSample] {
        var out: [IMUSample] = []
        out.reserveCapacity(data.count / 16)
        var o = 0
        while o + 16 <= data.count {
            out.append(IMUSample(
                timestampMs: leU32(data, o),
                ax: leI16(data, o + 4),  ay: leI16(data, o + 6),  az: leI16(data, o + 8),
                gx: leI16(data, o + 10), gy: leI16(data, o + 12), gz: leI16(data, o + 14)
            ))
            o += 16
        }
        return out
    }

    static let csvHeader = "ts_ms,ax_g,ay_g,az_g,gx_dps,gy_dps,gz_dps\n"

    func csvRow() -> String {
        String(format: "%u,%.6f,%.6f,%.6f,%.4f,%.4f,%.4f\n",
               timestampMs, axG, ayG, azG, gxDPS, gyDPS, gzDPS)
    }
}

// MARK: - ENV Sample (16 bytes LE)

struct ENVSample: Identifiable, Sendable {
    let id = UUID()
    let timestampMs: UInt32
    let tempMilliDegC: Int32
    let pressurePa: UInt32
    let humidityMilliPct: UInt32

    var tempC: Double       { Double(tempMilliDegC) / 1000.0 }
    var pressureHPa: Double { Double(pressurePa) / 100.0 }
    var humidityPct: Double { Double(humidityMilliPct) / 1000.0 }

    static func parseAll(_ data: Data) -> [ENVSample] {
        var out: [ENVSample] = []
        out.reserveCapacity(data.count / 16)
        var o = 0
        while o + 16 <= data.count {
            out.append(ENVSample(
                timestampMs: leU32(data, o),
                tempMilliDegC: leI32(data, o + 4),
                pressurePa: leU32(data, o + 8),
                humidityMilliPct: leU32(data, o + 12)
            ))
            o += 16
        }
        return out
    }

    static let csvHeader = "ts_ms,temp_c,pressure_hpa,humidity_pct\n"

    func csvRow() -> String {
        String(format: "%u,%.3f,%.2f,%.3f\n", timestampMs, tempC, pressureHPa, humidityPct)
    }
}

// MARK: - Discovered Device

struct DiscoveredDevice: Identifiable {
    let id: UUID
    let name: String
    var rssi: Int
    let peripheral: CBPeripheral
}

// MARK: - Little-endian helpers (internal, used by parsers above)

func leU16(_ d: Data, _ o: Int) -> UInt16 {
    UInt16(d[o]) | (UInt16(d[o + 1]) << 8)
}

func leU32(_ d: Data, _ o: Int) -> UInt32 {
    UInt32(d[o]) | (UInt32(d[o+1]) << 8) | (UInt32(d[o+2]) << 16) | (UInt32(d[o+3]) << 24)
}

func leI16(_ d: Data, _ o: Int) -> Int16 {
    Int16(bitPattern: leU16(d, o))
}

func leI32(_ d: Data, _ o: Int) -> Int32 {
    Int32(bitPattern: leU32(d, o))
}

// MARK: - CSV temp-file helper

func writeTempCSV(_ csv: String, named fileName: String) -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
    try? csv.write(to: url, atomically: true, encoding: .utf8)
    return url
}
