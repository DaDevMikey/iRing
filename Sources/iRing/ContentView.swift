import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var manager = RingBLEManager()
    @StateObject private var healthKit = HealthKitManager()
    @State private var showingSettings = false
    @State private var showingSetup = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    RingOverviewCard(manager: manager, showingSetup: $showingSetup)
                    ConnectionCard(manager: manager)
                    BatteryCard(manager: manager)
                    GestureCard(manager: manager)
                    TipsCard()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("iRing")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Ring settings")
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(manager: manager, healthKit: healthKit)
            }
            .sheet(isPresented: $showingSetup) {
                SetupView(manager: manager, firstLaunch: !manager.hasCompletedInitialSetup)
            }
            .onAppear {
                manager.start()
                if !manager.hasCompletedInitialSetup {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showingSetup = true
                    }
                }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active { manager.appBecameActive() }
            }
            .onChange(of: manager.isReady) { ready in
                if ready { showingSetup = false }
            }
            .onChange(of: manager.heartRate) { value in
                if let value { healthKit.saveHeartRate(value) }
            }
        }
    }
}

private struct RingOverviewCard: View {
    @ObservedObject var manager: RingBLEManager
    @Binding var showingSetup: Bool

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(.thinMaterial).frame(width: 124, height: 124)
                if let image = UIImage(named: manager.ringImageName) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(Circle())
                        .frame(width: 118, height: 118)
                } else {
                    Image(systemName: "circle.dashed.inset.filled")
                        .font(.system(size: 76, weight: .thin))
                }
            }
            VStack(spacing: 4) {
                Text(manager.ringModel).font(.title2.weight(.semibold))
                Text(manager.isReady ? "Connected" : "Not connected")
                    .font(.subheadline)
                    .foregroundStyle(manager.isReady ? .green : .secondary)
            }
            Button {
                if manager.isConnected {
                    manager.disconnect()
                } else {
                    showingSetup = true
                    manager.scanAndConnect()
                }
            } label: {
                Label(manager.isConnected ? "Disconnect" : "Connect",
                      systemImage: manager.isConnected ? "xmark" : "link")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .cardBackground()
    }
}

private struct SetupView: View {
    @ObservedObject var manager: RingBLEManager
    let firstLaunch: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if firstLaunch {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Welcome to iRing")
                                .font(.title2.weight(.semibold))
                            Text("This guided setup connects your iPhone directly to the ring, remembers the selected ring, and reconnects automatically when iOS already has it connected.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Label("Put the ring in its charging case and enable pairing mode.", systemImage: "battery.100.bolt")
                    Text("iRing scans for the ring directly. It does not need to appear in iOS Bluetooth Settings first.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Nearby rings") {
                    if manager.discoveredDevices.isEmpty {
                        Text("No ring found yet. Tap Scan and keep the case nearby.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(manager.discoveredDevices) { device in
                            HStack {
                                Image(systemName: "circle.dashed.inset.filled")
                                    .foregroundStyle(.blue)
                                VStack(alignment: .leading) {
                                    Text(device.name).font(.headline)
                                    Text("Signal \(device.rssi) dBm")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Connect") {
                                    manager.connect(to: device.id)
                                    dismiss()
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        manager.scanAndConnect()
                    } label: {
                        Label("Scan again", systemImage: "arrow.clockwise")
                    }
                    Button("Stop scanning") { manager.stopScanning() }
                }

                Section {
                    Text(manager.status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let recovery = manager.pairingRecoveryMessage {
                        Label(recovery, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("Set up your ring")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        manager.stopScanning()
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct ConnectionCard: View {
    @ObservedObject var manager: RingBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Connection", systemImage: "antenna.radiowaves.left.and.right")
            HStack {
                StatusDot(active: manager.isReady)
                Text(manager.isReady ? "Ready to use" : manager.isConnected ? "Connecting…" : "Disconnected")
                    .font(.headline)
                Spacer()
            }
            Text(manager.status)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .cardBackground()
    }
}

private struct BatteryCard: View {
    @ObservedObject var manager: RingBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardTitle("Ring battery", systemImage: "battery.75percent")
                Spacer()
                Text(manager.batteryLevel.map { "\($0)%" } ?? "—")
                    .font(.title3.weight(.semibold))
            }
            ProgressView(value: Double(manager.batteryLevel ?? 0), total: 100).tint(.green)
            Button { manager.requestBattery() } label: {
                Label("Check battery", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(!manager.isReady)
        }
        .cardBackground()
    }
}

private struct GestureCard: View {
    @ObservedObject var manager: RingBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardTitle("Gesture monitoring", systemImage: "hand.tap")
                Spacer()
                Text(manager.gesturesEnabled ? "On" : "Off")
                    .foregroundStyle(manager.gesturesEnabled ? .green : .secondary)
            }
            Text("Optional local monitoring for double-pinches. iOS does not provide Samsung's camera or alarm receivers, so iRing records the event instead of triggering those actions.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Enable monitoring") { manager.enableGestures() }.buttonStyle(.borderedProminent)
                Button("Disable monitoring") { manager.disableGestures() }.buttonStyle(.bordered)
            }
            .disabled(!manager.isReady)
            if let timestamp = manager.lastPinchTimestamp {
                Label("Last pinch \(timestamp.formatted(date: .abbreviated, time: .shortened))",
                      systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .cardBackground()
    }
}

private struct TipsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle("Tips", systemImage: "lightbulb")
            TipRow(icon: "dot.radiowaves.left.and.right", title: "Keep the ring nearby", detail: "Bluetooth setup and reconnect work best with the ring close to the iPhone.")
            TipRow(icon: "battery.100.bolt", title: "Pair from the case", detail: "Put the ring in its charging case and open the lid when entering pairing mode.")
            TipRow(icon: "heart.text.square", title: "For heart rate", detail: "Wear the ring snugly, authorize Apple Health in Settings, and enable Write heart rate.")
            TipRow(icon: "arrow.triangle.2.circlepath", title: "If pairing fails", detail: "Use Prepare ring for pairing and complete Samsung's official reset flow before scanning again.")
        }
        .cardBackground()
    }
}

private struct TipRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.blue)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct HeartRateCard: View {
    @ObservedObject var manager: RingBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardTitle("Heart rate", systemImage: "heart.fill")
                Spacer()
                Text(manager.heartRate.map { "\($0) BPM" } ?? "—")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(manager.heartRate == nil ? Color.secondary : Color.red)
            }
            Text("Live heart-rate notifications from the ring's standard Bluetooth service.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .cardBackground()
    }
}

private struct SettingsView: View {
    @ObservedObject var manager: RingBLEManager
    @ObservedObject var healthKit: HealthKitManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Ring") {
                    LabeledContent("Device", value: manager.deviceName)
                    LabeledContent("Model", value: manager.ringModel)
                    LabeledContent("Color", value: unavailableValue(manager.ringColor))
                    LabeledContent("Battery", value: manager.batteryLevel.map { "\($0)%" } ?? "Not available")
                    Button {
                        manager.refreshWearState()
                    } label: {
                        HStack {
                            LabeledContent("Wear state", value: unavailableValue(manager.wearState))
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(.blue)
                        }
                    }
                    .buttonStyle(.plain)
                    LabeledContent("Model number", value: unavailableValue(manager.modelNumber))
                    LabeledContent("Firmware", value: unavailableValue(manager.firmwareRevision))
                }
                Section("Connection") {
                    Toggle("Reconnect automatically", isOn: $manager.autoConnectEnabled)
                    Button("Reconnect") { manager.scanAndConnect() }
                    Button("Disconnect", role: .destructive) { manager.disconnect() }
                }
                Section {
                    if healthKit.isAvailable {
                        if healthKit.isAuthorized {
                            Toggle("Write heart rate", isOn: $healthKit.writeHeartRate)
                        } else {
                            Button("Authorize Apple Health") {
                                healthKit.requestAuthorization()
                            }
                        }
                        Text(healthKit.status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let lastSavedAt = healthKit.lastSavedAt {
                            Text("Last saved \(lastSavedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Apple Health is unavailable on this device.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Only heart-rate samples are supported in this initial HealthKit integration. iRing writes only after you authorize Apple Health and enable this switch.")
                }
                Section {
                    LabeledContent("Current firmware", value: unavailableValue(manager.firmwareRevision))
                    LabeledContent("FOTA service", value: manager.fotaAvailable ? "Detected" : "Not exposed")
                    Button {
                        manager.checkForSoftwareUpdate()
                    } label: {
                        Label("Check for software updates", systemImage: "arrow.clockwise")
                    }
                    Text(manager.softwareUpdateStatus)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Software update")
                } footer: {
                    Text("iRing currently discovers the ring's FOTA service and reports the current firmware. It does not download, verify, install, or reboot for an update yet.")
                }
                Section {
                    NavigationLink {
                        PairingGuideView(manager: manager)
                    } label: {
                        Label("Prepare ring for pairing", systemImage: "arrow.triangle.2.circlepath")
                    }
                } header: {
                    Text("Pairing")
                } footer: {
                    Text("This safely disconnects iRing and explains the official reset flow. iOS cannot erase the ring's Bluetooth bond from an app.")
                }
                Section {
                    NavigationLink { DebugView(manager: manager) } label: {
                        Label("Debug information", systemImage: "ladybug")
                    }
                } footer: {
                    Text("Protocol logs and raw packets are kept here for interoperability testing.")
                }
            }
            .navigationTitle("Ring settings")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct PairingGuideView: View {
    @ObservedObject var manager: RingBLEManager

    var body: some View {
        List {
            Section {
                Label("No ring data will be erased by iRing.", systemImage: "checkmark.shield")
                    .foregroundStyle(.green)
                Text("Samsung's official pairing/reset flow must release the existing phone bond. iRing does not send an unverified factory-reset command.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Before pairing another phone") {
                Text("1. Disconnect iRing.")
                Text("2. On the current Android phone, open Galaxy Wearable and remove or reset the ring using Samsung's own flow.")
                Text("3. Put the ring in its charging case and enable pairing mode.")
                Text("4. Return to iRing and choose Set up your ring, then select the ring from the scan results.")
            }
            Section {
                Button("Disconnect and prepare") {
                    manager.prepareForPairing()
                }
                .foregroundStyle(.red)
            } footer: {
                Text(manager.status)
            }
        }
        .navigationTitle("Prepare for pairing")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct DebugView: View {
    @ObservedObject var manager: RingBLEManager

    var body: some View {
        List {
            Section("Protocol") {
                LabeledContent("Session", value: manager.sessionState)
                LabeledContent("Services", value: manager.discoveredServices)
                Text(manager.status).font(.footnote).foregroundStyle(.secondary)
            }
            Section("Device information") {
                LabeledContent("Manufacturer", value: unavailableValue(manager.manufacturer))
                LabeledContent("Model", value: unavailableValue(manager.modelNumber))
                LabeledContent("Firmware", value: unavailableValue(manager.firmwareRevision))
                LabeledContent("Hardware", value: unavailableValue(manager.hardwareRevision))
                LabeledContent("Software", value: unavailableValue(manager.softwareRevision))
            }
            Section("Latest incoming packet") {
                Text(manager.lastRawLog)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                Button("Retry notification subscription") { manager.retryNotifications() }
                    .disabled(!manager.isConnected)
            }
        }
        .navigationTitle("Debug")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CardTitle: View {
    let title: String
    let systemImage: String

    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View { Label(title, systemImage: systemImage).font(.headline) }
}

private struct StatusDot: View {
    let active: Bool
    var body: some View {
        Circle().fill(active ? Color.green : Color.secondary.opacity(0.35)).frame(width: 10, height: 10)
    }
}

private extension View {
    func cardBackground() -> some View {
        padding(16).background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private func unavailableValue(_ value: String) -> String {
    value == "—" || value.isEmpty || value.caseInsensitiveCompare("unknown") == .orderedSame
        ? "Not exposed by the ring"
        : value
}

#Preview { ContentView() }
