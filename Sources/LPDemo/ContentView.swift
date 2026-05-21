import SwiftUI

struct ContentView: View {
    @StateObject private var ble = BLEManager()
    @State private var showShare = false
    @State private var csvURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statusCard
                    actionButtons
                    if case .transferring = ble.state {
                        progressCard
                    }
                    if case .done = ble.state {
                        resultsCard
                    }
                    if case .error(let msg) = ble.state {
                        errorCard(msg)
                    }
                }
                .padding()
            }
            .navigationTitle("LPDemo BLE")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showShare) {
            if let url = csvURL {
                ShareSheet(url: url)
            }
        }
    }

    private var statusCard: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(dotColor)
                .frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.headline)
                if isConnectedOrDone {
                    Text("Buffer: \(ble.sampleCount) samples")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var actionButtons: some View {
        switch ble.state {
        case .idle, .error:
            Button {
                ble.startScan()
            } label: {
                Label("Scan for SensorBoard", systemImage: "antenna.radiowaves.left.and.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!ble.btPoweredOn)

        case .scanning:
            VStack(spacing: 8) {
                HStack { ProgressView(); Text("Scanning…").padding(.leading, 8) }
                Button("Stop Scan") { ble.stopScan() }
                    .buttonStyle(.bordered)
            }

        case .connecting:
            HStack { ProgressView(); Text("Connecting…").padding(.leading, 8) }

        case .connected:
            VStack(spacing: 8) {
                Button {
                    ble.startTransfer()
                } label: {
                    Label("Download Data", systemImage: "arrow.down.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button("Disconnect") { ble.disconnect() }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
            }

        case .transferring:
            Text("Receiving data…")
                .foregroundStyle(.secondary)

        case .done:
            VStack(spacing: 8) {
                Button {
                    ble.startTransfer()
                } label: {
                    Label("Download Again", systemImage: "arrow.down.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    ble.clearBuffer()
                } label: {
                    Label("Clear Device Buffer", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                Button("Disconnect") { ble.disconnect() }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var progressCard: some View {
        VStack(spacing: 8) {
            ProgressView(value: ble.transferProgress)
                .progressViewStyle(.linear)
            Text("\(Int(ble.transferProgress * 100))%  ·  \(ble.receiveBufferCount) / \(ble.expectedByteCount) bytes")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var resultsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Received \(ble.receivedSamples.count) samples")
                .font(.headline)
            if let csv = ble.csvData {
                ScrollView {
                    Text(String(csv.prefix(600)) + (csv.count > 600 ? "\n…" : ""))
                        .font(.system(.caption2, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 180)
                .padding(8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                Button {
                    let url = FileManager.default.temporaryDirectory
                        .appendingPathComponent("sensor_data.csv")
                    try? csv.write(to: url, atomically: true, encoding: .utf8)
                    csvURL = url
                    showShare = true
                } label: {
                    Label("Share CSV", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func errorCard(_ msg: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(msg)
                .font(.caption)
                .foregroundStyle(.red)
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var dotColor: Color {
        switch ble.state {
        case .idle:        return .gray
        case .scanning:    return .yellow
        case .connecting:  return .orange
        case .connected:   return .green
        case .transferring: return .blue
        case .done:        return .green
        case .error:       return .red
        }
    }

    private var statusTitle: String {
        switch ble.state {
        case .idle:          return ble.btPoweredOn ? "Ready" : "Bluetooth off"
        case .scanning:      return "Scanning…"
        case .connecting:    return "Connecting…"
        case .connected:     return "Connected — SensorBoard"
        case .transferring:  return "Transferring…"
        case .done:          return "Transfer complete"
        case .error:         return "Error"
        }
    }

    private var isConnectedOrDone: Bool {
        switch ble.state {
        case .connected, .done: return true
        default: return false
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
