import SwiftUI

struct ENVDataView: View {
    let samples: [ENVSample]

    var body: some View {
        List {
            if samples.isEmpty {
                ContentUnavailableView("No ENV Data", systemImage: "thermometer.medium")
            } else {
                exportSection
                samplesSection
            }
        }
        .navigationTitle("ENV Data (\(samples.count))")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Export

    private var exportSection: some View {
        Section {
            let csv = ENVSample.csvHeader + samples.map { $0.csvRow() }.joined()
            ShareLink(item: writeTempCSV(csv, named: "env_data.csv")) {
                Label("Export CSV (\(samples.count) rows)", systemImage: "square.and.arrow.up")
            }
        }
    }

    // MARK: - Samples

    private var samplesSection: some View {
        Section("Records") {
            ForEach(samples) { s in
                ENVSampleRow(sample: s)
            }
        }
    }
}

private struct ENVSampleRow: View {
    let sample: ENVSample

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(format: "t = %u ms", sample.timestampMs))
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                envCell("Temp", String(format: "%.2f °C", sample.tempC), .red)
                envCell("Press", String(format: "%.1f hPa", sample.pressureHPa), .blue)
                envCell("Hum", String(format: "%.1f %%", sample.humidityPct), .teal)
            }
        }
        .padding(.vertical, 4)
    }

    private func envCell(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
