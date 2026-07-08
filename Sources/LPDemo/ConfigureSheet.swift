import SwiftUI

struct ConfigureSheet: View {
    @EnvironmentObject var ble: BLEManager
    @Environment(\.dismiss) private var dismiss

    @State private var draft: SensorConfig = SensorConfig()

    private let imuRates = [12, 25, 50, 100, 200]

    var body: some View {
        NavigationStack {
            Form {
                sensorMaskSection
                imuSection
                envSection
            }
            .navigationTitle("Configure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Apply") {
                        ble.writeConfig(draft)
                        dismiss()
                    }
                }
            }
        }
        .onAppear { draft = ble.config }
    }

    // MARK: - Sensor mask

    private var sensorMaskSection: some View {
        Section("Sensor Mask") {
            Toggle("Accelerometer (bit 0)", isOn: $draft.accel)
            Toggle("Gyroscope (bit 1)", isOn: $draft.gyro)
            Toggle("Temperature (bit 2)", isOn: $draft.temp)
            Toggle("Pressure (bit 3)", isOn: $draft.pressure)
            Toggle("Humidity (bit 4)", isOn: $draft.humidity)

            HStack {
                Text("Mask byte")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "0x%02X", draft.sensorMask))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - IMU section

    private var imuSection: some View {
        Section {
            Picker("Sample Rate", selection: $draft.imuHz) {
                ForEach(imuRates, id: \.self) { hz in
                    Text("\(hz) Hz").tag(hz)
                }
            }
            .pickerStyle(.menu)

            if draft.imuHz == 0 {
                Text("IMU disabled")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("BMI270 — IMU")
        } footer: {
            Text("Valid rates: 12, 25, 50, 100, 200 Hz. Ring buffer: 512 samples.")
        }
    }

    // MARK: - ENV section

    private var envSection: some View {
        Section {
            Stepper(value: $draft.envInterval, in: 3...3600) {
                HStack {
                    Text("Interval")
                    Spacer()
                    Text("\(draft.envInterval) s")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("BME680 — Environment")
        } footer: {
            Text("Minimum 3 s. Flash storage: 64 records.")
        }
    }
}
