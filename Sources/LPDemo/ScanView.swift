import SwiftUI

struct ScanView: View {
    @EnvironmentObject var ble: BLEManager

    var body: some View {
        List {
            if ble.discoveredDevices.isEmpty && ble.isScanning {
                HStack {
                    ProgressView()
                    Text("Scanning for LPDemo…")
                        .foregroundStyle(.secondary)
                        .padding(.leading, 8)
                }
            }

            ForEach(ble.discoveredDevices) { device in
                Button {
                    ble.connect(device)
                } label: {
                    DeviceRow(device: device)
                }
                .foregroundStyle(.primary)
            }
        }
        .navigationTitle("LPDemo BLE")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if ble.isScanning {
                    Button("Stop") { ble.stopScan() }
                } else {
                    Button("Scan") { ble.startScan() }
                        .disabled(!ble.btAvailable)
                }
            }
        }
        .overlay {
            if !ble.isScanning && ble.discoveredDevices.isEmpty {
                ContentUnavailableView(
                    "No Devices Found",
                    systemImage: "antenna.radiowaves.left.and.right.slash",
                    description: Text(ble.btAvailable ? "Tap Scan to search for LPDemo." : "Enable Bluetooth to scan.")
                )
            }
        }
        .onAppear {
            if ble.btAvailable && !ble.isScanning {
                ble.startScan()
            }
        }
        .alert("Error", isPresented: Binding(
            get: { ble.errorMessage != nil },
            set: { if !$0 { ble.errorMessage = nil } }
        )) {
            Button("OK") { ble.errorMessage = nil }
        } message: {
            Text(ble.errorMessage ?? "")
        }
    }
}

private struct DeviceRow: View {
    let device: DiscoveredDevice

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.body)
                Text(device.id.uuidString.prefix(8).lowercased())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: rssiIcon(device.rssi))
                    .imageScale(.small)
                Text("\(device.rssi) dBm")
                    .font(.caption)
            }
            .foregroundStyle(rssiColor(device.rssi))
        }
        .padding(.vertical, 4)
    }

    private func rssiIcon(_ rssi: Int) -> String {
        switch rssi {
        case (-60)...:      return "wifi"
        case (-75)..<(-60): return "wifi"
        case (-90)..<(-75): return "wifi.exclamationmark"
        default:             return "wifi.slash"
        }
    }

    private func rssiColor(_ rssi: Int) -> Color {
        switch rssi {
        case (-60)...:      return .green
        case (-75)..<(-60): return .yellow
        default:             return .red
        }
    }
}
