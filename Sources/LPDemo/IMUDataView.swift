import Charts
import SwiftUI

struct IMUDataView: View {
    let samples: [IMUSample]

    @State private var chartAxis: ChartAxis = .ax

    enum ChartAxis: String, CaseIterable, Identifiable {
        case ax, ay, az, gx, gy, gz
        var id: String { rawValue }
        var label: String {
            switch self {
            case .ax: return "ax (g)"
            case .ay: return "ay (g)"
            case .az: return "az (g)"
            case .gx: return "gx (°/s)"
            case .gy: return "gy (°/s)"
            case .gz: return "gz (°/s)"
            }
        }
    }

    var body: some View {
        List {
            if samples.isEmpty {
                ContentUnavailableView("No IMU Data", systemImage: "gyroscope")
            } else {
                chartSection
                exportSection
                samplesSection
            }
        }
        .navigationTitle("IMU Data (\(samples.count))")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Chart

    private var chartSection: some View {
        Section {
            Picker("Axis", selection: $chartAxis) {
                ForEach(ChartAxis.allCases) { axis in
                    Text(axis.rawValue).tag(axis)
                }
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 4)

            Chart(samples) { s in
                LineMark(
                    x: .value("Time (ms)", Double(s.timestampMs)),
                    y: .value(chartAxis.label, value(of: s))
                )
                .foregroundStyle(.blue)
                .lineStyle(StrokeStyle(lineWidth: 1))
            }
            .frame(height: 200)
            .chartXAxisLabel("Time (ms)")
            .chartYAxisLabel(chartAxis.label)
        } header: {
            Text("Chart — \(chartAxis.label)")
        }
    }

    private func value(of s: IMUSample) -> Double {
        switch chartAxis {
        case .ax: return s.axG
        case .ay: return s.ayG
        case .az: return s.azG
        case .gx: return s.gxDPS
        case .gy: return s.gyDPS
        case .gz: return s.gzDPS
        }
    }

    // MARK: - Export

    private var exportSection: some View {
        Section {
            let csv = IMUSample.csvHeader + samples.map { $0.csvRow() }.joined()
            ShareLink(item: writeTempCSV(csv, named: "imu_data.csv")) {
                Label("Export CSV (\(samples.count) rows)", systemImage: "square.and.arrow.up")
            }
        }
    }

    // MARK: - Samples list (capped for performance)

    private var samplesSection: some View {
        let displayed = Array(samples.prefix(200))
        return Section {
            ForEach(displayed) { s in
                IMUSampleRow(sample: s)
            }
            if samples.count > 200 {
                Text("… \(samples.count - 200) more rows (export CSV for full data)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Samples\(samples.count > 200 ? " (showing first 200)" : "")")
        }
    }
}

private struct IMUSampleRow: View {
    let sample: IMUSample

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(format: "t = %u ms", sample.timestampMs))
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(spacing: 0) {
                axCell("ax", sample.axG, "g")
                axCell("ay", sample.ayG, "g")
                axCell("az", sample.azG, "g")
            }
            HStack(spacing: 0) {
                axCell("gx", sample.gxDPS, "°/s")
                axCell("gy", sample.gyDPS, "°/s")
                axCell("gz", sample.gzDPS, "°/s")
            }
        }
        .padding(.vertical, 2)
    }

    private func axCell(_ label: String, _ value: Double, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(String(format: "%.4f \(unit)", value))
                .font(.system(.caption, design: .monospaced))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
