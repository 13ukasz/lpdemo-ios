# lpdemo-ios

iOS PoC app for downloading sensor data from an nRF52840-based board over BLE.

## What it does

1. Scans for a BLE peripheral advertising as `SensorBoard`
2. Connects and reads the sample count from the Status characteristic
3. On "Download Data" — sends `START_TRANSFER` and reassembles streamed packets
4. Displays a preview of received samples and lets you export a CSV file
5. Optionally clears the device buffer with `CLEAR_BUFFER`

## BLE protocol

See [`../low-power-demo/samples/ble_data_transfer/BLE_INTEGRATION_GUIDE.md`](../low-power-demo/samples/ble_data_transfer/BLE_INTEGRATION_GUIDE.md).

## Requirements

- [xtool](https://xtool.sh) — Xcode replacement for Linux
- iOS 17+ device
- nRF52840 DK running the `ble_data_transfer` sample firmware

## Build & run

```bash
xtool dev run
```

## Project structure

```
lpdemo-ios/
├── Package.swift               # SwiftPM package (iOS 17, library target)
├── xtool.yml                   # xtool config: bundle ID + Bluetooth permission plist
├── CustomInfo.plist            # NSBluetoothAlwaysUsageDescription
└── Sources/LPDemo/
    ├── LPDemoApp.swift         # App entry point
    ├── BLEManager.swift        # CoreBluetooth logic
    ├── SensorSample.swift      # Data model, parser, CSV export
    └── ContentView.swift       # SwiftUI UI
```
