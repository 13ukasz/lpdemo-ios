# LPDemo for iOS

iOS app for controlling a low-power nRF52840 sensor board over Bluetooth LE and downloading the data it records.

The board logs motion data (accelerometer, gyroscope) and environmental data (temperature, pressure, humidity). The app lets you start and stop recording, check the board's status and battery level, and pull the data to your phone.

## Features

- Find nearby boards and connect to one
- See the board's status, battery level and how much data is stored
- Choose which sensors are active and how often they sample
- Start and stop recording
- Download recorded data, view it as a chart or table and export it to CSV
- Erase stored data on the board

## Requirements

- iPhone with iOS 17 or later
- nRF52840 board running the LPDemo firmware
- [xtool](https://xtool.sh) to build and install the app (works on Linux, no Xcode needed)

## Build and run

Connect your iPhone and run:

```bash
xtool dev run
```

## Usage

1. Open the app and tap **Scan**.
2. Pick your board from the list.
3. Tap **Configure** to choose sensors and sample rates, then **Apply**.
4. Tap **Start Capture**, then **Stop Capture** when you're done.
5. Tap **Transfer IMU Data** or **Transfer ENV Data** to download the recordings.
6. Open the downloaded data to view it or export it to CSV.
