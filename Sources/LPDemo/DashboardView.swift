import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var ble: BLEManager

    @State private var showConfig = false
    @State private var showClearAlert = false
    @State private var showIMUData = false
    @State private var showENVData = false

    var body: some View {
        List {
            statusSection
            bufferSection
            controlSection
            if ble.isTransferring { transferSection }
            dataLinksSection
        }
        .navigationTitle("Dashboard")
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Configure") { showConfig = true }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button("Disconnect", role: .destructive) { ble.disconnect() }
            }
        }
        .sheet(isPresented: $showConfig) {
            ConfigureSheet()
        }
        .navigationDestination(isPresented: $showIMUData) {
            IMUDataView(samples: ble.imuSamples)
        }
        .navigationDestination(isPresented: $showENVData) {
            ENVDataView(samples: ble.envSamples)
        }
        .alert("Clear All Data?", isPresented: $showClearAlert) {
            Button("Clear", role: .destructive) { ble.clearAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Stops capture and erases all IMU and ENV data on the board. This cannot be undone.")
        }
        .onChange(of: ble.transferCount) { _, _ in
            switch ble.lastTransferType {
            case .imu: showIMUData = true
            case .env: showENVData = true
            case nil:  break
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

    // MARK: - Sections

    private var statusSection: some View {
        Section("Board") {
            HStack {
                Circle()
                    .fill(ble.boardStatus.state.color)
                    .frame(width: 10, height: 10)
                Text(ble.boardStatus.state.label)
                    .font(.headline)
                Spacer()
                batteryLabel
                if ble.negotiatedMTU > 0 {
                    Text("MTU \(ble.negotiatedMTU)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if ble.boardStatus.state == .capturing {
                Label {
                    Text(ble.config.summary)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "waveform")
                }
                .font(.caption)
            }
        }
    }

    private var batteryLabel: some View {
        let status = ble.boardStatus
        return HStack(spacing: 4) {
            Image(systemName: batteryIconName(for: status))
                .foregroundStyle(batteryColor(for: status))
            Text(status.batteryAvailable ? "\(status.battSoc)% · \(status.batteryVoltageString)" : "—")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func batteryIconName(for status: BoardStatus) -> String {
        guard status.batteryAvailable else { return "battery.0" }
        switch status.battSoc {
        case 0..<10:  return "battery.0"
        case 10..<40: return "battery.25"
        case 40..<60: return "battery.50"
        case 60..<90: return "battery.75"
        default:      return "battery.100"
        }
    }

    private func batteryColor(for status: BoardStatus) -> Color {
        guard status.batteryAvailable else { return .secondary }
        return status.battSoc < 20 ? .red : .secondary
    }

    private var bufferSection: some View {
        Section("Buffers") {
            HStack {
                Label("IMU", systemImage: "gyroscope")
                Spacer()
                Text("\(ble.boardStatus.imuCount) samples")
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(ble.boardStatus.imuCount), total: 512)
                .tint(.blue)

            HStack {
                Label("ENV", systemImage: "thermometer.medium")
                Spacer()
                Text("\(ble.boardStatus.envCount) records")
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(ble.boardStatus.envCount), total: 64)
                .tint(.green)
        }
    }

    private var controlSection: some View {
        Section("Controls") {
            switch ble.boardStatus.state {
            case .idle, .transferring:
                Button {
                    ble.startCapture()
                } label: {
                    Label("Start Capture", systemImage: "record.circle")
                        .foregroundStyle(.green)
                }
                .disabled(ble.isTransferring)

            case .capturing:
                Button {
                    ble.stopCapture()
                } label: {
                    Label("Stop Capture", systemImage: "stop.circle")
                        .foregroundStyle(.red)
                }
            }

            Button {
                ble.transferIMU()
            } label: {
                Label("Transfer IMU Data", systemImage: "arrow.down.circle")
            }
            .disabled(ble.isTransferring || ble.boardStatus.imuCount == 0)

            Button {
                ble.transferENV()
            } label: {
                Label("Transfer ENV Data", systemImage: "arrow.down.circle.fill")
            }
            .disabled(ble.isTransferring || ble.boardStatus.envCount == 0)

            Button(role: .destructive) {
                showClearAlert = true
            } label: {
                Label("Clear All", systemImage: "trash")
            }
            .disabled(ble.isTransferring)
        }
    }

    private var transferSection: some View {
        Section("Transfer") {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: ble.transferProgress)
                    .progressViewStyle(.linear)
                Text("\(Int(ble.transferProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private var dataLinksSection: some View {
        Section("Stored Data") {
            if !ble.imuSamples.isEmpty {
                Button {
                    showIMUData = true
                } label: {
                    HStack {
                        Label("IMU Samples", systemImage: "chart.xyaxis.line")
                        Spacer()
                        Text("\(ble.imuSamples.count)")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                            .imageScale(.small)
                    }
                }
                .foregroundStyle(.primary)
            }

            if !ble.envSamples.isEmpty {
                Button {
                    showENVData = true
                } label: {
                    HStack {
                        Label("ENV Records", systemImage: "thermometer.medium")
                        Spacer()
                        Text("\(ble.envSamples.count)")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                            .imageScale(.small)
                    }
                }
                .foregroundStyle(.primary)
            }

            if ble.imuSamples.isEmpty && ble.envSamples.isEmpty {
                Text("No data transferred yet")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
    }
}
