import SwiftUI

struct ContentView: View {
    @EnvironmentObject var ble: BLEManager

    var body: some View {
        NavigationStack {
            if ble.isConnected {
                DashboardView()
            } else {
                ScanView()
            }
        }
    }
}
