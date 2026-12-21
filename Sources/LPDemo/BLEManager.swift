@preconcurrency import CoreBluetooth
import Foundation

@MainActor
final class BLEManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published var btAvailable = false
    @Published var isScanning = false
    @Published var discoveredDevices: [DiscoveredDevice] = []

    @Published var isConnected = false
    @Published var boardStatus = BoardStatus()
    @Published var config = SensorConfig()

    @Published var isTransferring = false
    @Published var transferProgress: Double = 0
    @Published var transferCount: Int = 0       // increments on each EOF
    @Published var lastTransferType: DataTransferType? = nil

    @Published var imuSamples: [IMUSample] = []
    @Published var envSamples: [ENVSample] = []

    @Published var errorMessage: String? = nil
    @Published var negotiatedMTU: Int = 0

    // MARK: - Private

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var configChar: CBCharacteristic?
    private var controlChar: CBCharacteristic?
    private var statusChar: CBCharacteristic?
    private var dataChar: CBCharacteristic?

    private var xferType: DataTransferType = .imu
    private var xferTotalBytes = 0
    private var xferBuffer = Data()

    // MARK: - Init

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Scan

    func startScan() {
        guard btAvailable else { return }
        discoveredDevices = []
        isScanning = true
        errorMessage = nil
        central.scanForPeripherals(
            withServices: [.lpService],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
    }

    // MARK: - Connect / Disconnect

    func connect(_ device: DiscoveredDevice) {
        stopScan()
        errorMessage = nil
        peripheral = device.peripheral
        device.peripheral.delegate = self
        central.connect(device.peripheral, options: nil)
    }

    func disconnect() {
        if let p = peripheral { central.cancelPeripheralConnection(p) }
    }

    // MARK: - Config

    func writeConfig(_ cfg: SensorConfig) {
        guard let p = peripheral, let c = configChar else { return }
        config = cfg
        p.writeValue(cfg.toBytes(), for: c, type: .withResponse)
    }

    // MARK: - Control commands

    func startCapture()  { writeControl(0x01) }
    func stopCapture()   { writeControl(0x02) }

    func transferIMU() {
        xferType = .imu
        imuSamples = []
        xferBuffer = Data()
        transferProgress = 0
        writeControl(0x03)
    }

    func transferENV() {
        xferType = .env
        envSamples = []
        xferBuffer = Data()
        transferProgress = 0
        writeControl(0x04)
    }

    func clearAll() { writeControl(0x05) }

    private func writeControl(_ byte: UInt8) {
        guard let p = peripheral, let c = controlChar else { return }
        p.writeValue(Data([byte]), for: c, type: .withResponse)
    }

    // MARK: - Data packet parser

    private func handleDataPacket(_ data: Data) {
        guard !data.isEmpty else { return }
        switch data[0] {
        case 0xFF:
            guard data.count >= 8 else { return }
            // Byte 1: data_type  Bytes 2-3: sample_count  Bytes 4-7: total_bytes
            if data[1] == 0x01 { xferType = .imu }
            else if data[1] == 0x02 { xferType = .env }
            xferTotalBytes = Int(leU32(data, 4))
            xferBuffer = Data()
            xferBuffer.reserveCapacity(xferTotalBytes)
            isTransferring = true
            transferProgress = 0

        case 0x01:
            // Bytes 1-2: sequence  Bytes 3+: payload
            guard data.count > 3 else { return }
            xferBuffer.append(data.subdata(in: 3..<data.count))
            if xferTotalBytes > 0 {
                transferProgress = min(1.0, Double(xferBuffer.count) / Double(xferTotalBytes))
            }

        case 0xFE:
            transferProgress = 1.0
            isTransferring = false
            switch xferType {
            case .imu: imuSamples = IMUSample.parseAll(xferBuffer)
            case .env: envSamples = ENVSample.parseAll(xferBuffer)
            }
            lastTransferType = xferType
            transferCount += 1
            xferBuffer = Data()

        default:
            break
        }
    }

    // MARK: - Status parser

    private func handleStatus(_ data: Data) {
        if let s = BoardStatus.parse(data) {
            boardStatus = s
        }
    }

    // MARK: - Cleanup on disconnect

    private func resetOnDisconnect() {
        isConnected = false
        isTransferring = false
        peripheral = nil
        configChar = nil; controlChar = nil; statusChar = nil; dataChar = nil
        boardStatus = BoardStatus()
        negotiatedMTU = 0
        xferBuffer = Data()
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let on = central.state == .poweredOn
        MainActor.assumeIsolated { btAvailable = on }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name
            ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? "Unknown"
        let deviceID = peripheral.identifier
        let rssiVal  = RSSI.intValue
        MainActor.assumeIsolated {
            if let idx = discoveredDevices.firstIndex(where: { $0.id == deviceID }) {
                discoveredDevices[idx].rssi = rssiVal
            } else {
                discoveredDevices.append(
                    DiscoveredDevice(id: deviceID, name: name, rssi: rssiVal, peripheral: peripheral)
                )
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            peripheral.discoverServices([.lpService])
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        MainActor.assumeIsolated { resetOnDisconnect() }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        let msg = error?.localizedDescription ?? "unknown error"
        MainActor.assumeIsolated {
            errorMessage = "Connect failed: \(msg)"
            resetOnDisconnect()
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            for svc in peripheral.services ?? [] where svc.uuid == .lpService {
                peripheral.discoverCharacteristics(
                    [.lpConfig, .lpControl, .lpStatus, .lpData], for: svc)
            }
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        MainActor.assumeIsolated {
            for char in service.characteristics ?? [] {
                switch char.uuid {
                case .lpConfig:
                    configChar = char
                case .lpControl:
                    controlChar = char
                case .lpStatus:
                    statusChar = char
                    peripheral.setNotifyValue(true, for: char)
                    peripheral.readValue(for: char)
                case .lpData:
                    dataChar = char
                    peripheral.setNotifyValue(true, for: char)
                default:
                    break
                }
            }
            // Store negotiated MTU (withoutResponse limit = ATT_MTU - 3)
            negotiatedMTU = peripheral.maximumWriteValueLength(for: .withoutResponse) + 3
            isConnected = true
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        let uuid = characteristic.uuid
        MainActor.assumeIsolated {
            switch uuid {
            case .lpStatus: handleStatus(data)
            case .lpData:   handleDataPacket(data)
            default:        break
            }
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard let err = error else { return }
        let msg = err.localizedDescription
        MainActor.assumeIsolated { errorMessage = "Write error: \(msg)" }
    }
}
