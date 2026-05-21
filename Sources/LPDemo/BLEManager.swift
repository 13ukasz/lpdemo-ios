@preconcurrency import CoreBluetooth
import Foundation

extension CBUUID {
    static let sensorService = CBUUID(string: "1234FEF0-1234-1234-1234-123456789012")
    static let control       = CBUUID(string: "1234FEF1-1234-1234-1234-123456789012")
    static let status        = CBUUID(string: "1234FEF2-1234-1234-1234-123456789012")
    static let data          = CBUUID(string: "1234FEF3-1234-1234-1234-123456789012")
}

enum BLEState {
    case idle
    case scanning
    case connecting
    case connected
    case transferring
    case done
    case error(String)
}

@MainActor
final class BLEManager: NSObject, ObservableObject {
    @Published var state: BLEState = .idle
    @Published var btPoweredOn = false
    @Published var sampleCount = 0
    @Published var transferProgress: Double = 0
    @Published var receiveBufferCount = 0
    @Published var expectedByteCount = 0
    @Published var receivedSamples: [SensorSample] = []
    @Published var csvData: String? = nil

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var controlChar: CBCharacteristic?
    private var statusChar: CBCharacteristic?
    private var dataChar: CBCharacteristic?

    private var receiveBuffer = Data()
    private var expectedBytes = 0

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard btPoweredOn else { return }
        state = .scanning
        central.scanForPeripherals(withServices: [.sensorService],
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central.stopScan()
        state = .idle
    }

    func disconnect() {
        if let p = peripheral {
            central.cancelPeripheralConnection(p)
        }
    }

    func startTransfer() {
        guard case .connected = state,
              let ctrl = controlChar,
              let p = peripheral else { return }
        state = .transferring
        receiveBuffer = Data()
        expectedBytes = 0
        transferProgress = 0
        receiveBufferCount = 0
        expectedByteCount = 0
        csvData = nil
        receivedSamples = []
        p.writeValue(Data([0x01]), for: ctrl, type: .withResponse)
    }

    func clearBuffer() {
        guard let ctrl = controlChar, let p = peripheral else { return }
        p.writeValue(Data([0x02]), for: ctrl, type: .withResponse)
    }

    private func handleDataPacket(_ data: Data) {
        guard !data.isEmpty else { return }
        switch data[0] {
        case 0xFF:
            guard data.count >= 5 else { return }
            let sc = UInt16(data[1]) | (UInt16(data[2]) << 8)
            let tb = UInt16(data[3]) | (UInt16(data[4]) << 8)
            expectedBytes = Int(tb)
            expectedByteCount = expectedBytes
            sampleCount = Int(sc)
            receiveBuffer = Data()
            receiveBuffer.reserveCapacity(expectedBytes)
            receiveBufferCount = 0

        case 0x01:
            guard data.count > 3 else { return }
            receiveBuffer.append(data[3...])
            receiveBufferCount = receiveBuffer.count
            if expectedBytes > 0 {
                transferProgress = Double(receiveBuffer.count) / Double(expectedBytes)
            }

        case 0xFE:
            transferProgress = 1.0
            if receiveBuffer.count == expectedBytes {
                let samples = parseSamples(receiveBuffer)
                receivedSamples = samples
                sampleCount = samples.count
                csvData = exportCSV(samples)
                state = .done
            } else {
                state = .error("Transfer error: got \(receiveBuffer.count)B, expected \(expectedBytes)B")
            }

        default:
            break
        }
    }

    private func handleStatusData(_ data: Data) {
        guard data.count >= 2 else { return }
        let count = UInt16(data[0]) | (UInt16(data[1]) << 8)
        sampleCount = Int(count)
    }
}

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let on = central.state == .poweredOn
        MainActor.assumeIsolated {
            btPoweredOn = on
            if !on { state = .idle }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any],
                                    rssi RSSI: NSNumber) {
        MainActor.assumeIsolated {
            central.stopScan()
            self.peripheral = peripheral
            peripheral.delegate = self
            state = .connecting
            central.connect(peripheral, options: nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            peripheral.discoverServices([.sensorService])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        MainActor.assumeIsolated {
            self.peripheral = nil
            controlChar = nil
            statusChar = nil
            dataChar = nil
            state = .idle
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didFailToConnect peripheral: CBPeripheral,
                                    error: Error?) {
        let msg = error?.localizedDescription ?? "unknown"
        MainActor.assumeIsolated {
            state = .error("Failed to connect: \(msg)")
        }
    }
}

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let services = peripheral.services else { return }
            for service in services where service.uuid == .sensorService {
                peripheral.discoverCharacteristics([.control, .status, .data], for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        MainActor.assumeIsolated {
            for char in service.characteristics ?? [] {
                switch char.uuid {
                case .data:
                    dataChar = char
                    peripheral.setNotifyValue(true, for: char)
                case .status:
                    statusChar = char
                    peripheral.setNotifyValue(true, for: char)
                    peripheral.readValue(for: char)
                case .control:
                    controlChar = char
                default:
                    break
                }
            }
            state = .connected
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        let uuid = characteristic.uuid
        MainActor.assumeIsolated {
            switch uuid {
            case .data:   handleDataPacket(data)
            case .status: handleStatusData(data)
            default:      break
            }
        }
    }
}
