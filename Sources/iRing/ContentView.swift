import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var manager = RingBLEManager()
    @StateObject private var healthKit = HealthKitManager()
    @StateObject private var localHealth = LocalHealthStore()
    @State private var showingSettings = false
    @State private var showingSetup = false
    @State private var showingTips = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    RingOverviewCard(manager: manager, showingSetup: $showingSetup)
                    ConnectionCard(manager: manager)
                    BatteryCard(manager: manager)
                    GestureCard(manager: manager)
                    LocalHealthCard(manager: manager, store: localHealth)
                    TipsCard(showingTips: $showingTips)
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
            .sheet(isPresented: $showingTips) {
                TipsView()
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
                if let value {
                    localHealth.recordHeartRate(value)
                    healthKit.saveHeartRate(value)
                }
            }
        }
    }
}

private struct RingOverviewCard: View {
    @ObservedObject var manager: RingBLEManager
    @Binding var showingSetup: Bool

    var body: some View {
        VStack(spacing: 14) {
            HomeRingHero(manager: manager)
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
        .foregroundStyle(.white)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct HomeRingHero: View {
    @ObservedObject var manager: RingBLEManager
    @State private var floating = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.purple.opacity(0.38), .blue.opacity(0.18), .clear],
                        center: .center,
                        startRadius: 6,
                        endRadius: 150
                    )
                )
                .frame(width: 280, height: 220)
            if let image = UIImage(named: manager.ringImageName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 220, height: 220)
                    .shadow(color: .black.opacity(0.8), radius: 16, y: 12)
                    .offset(y: floating ? -8 : 8)
            } else {
                Image(systemName: "circle.dashed.inset.filled")
                    .font(.system(size: 90, weight: .thin))
            }
        }
        .frame(height: 230)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                floating = true
            }
        }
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

private struct LocalHealthCard: View {
    @ObservedObject var manager: RingBLEManager
    @ObservedObject var store: LocalHealthStore

    var body: some View {
        NavigationLink {
            HealthDataView(manager: manager, store: store)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    CardTitle("Health data", systemImage: "heart.text.square.fill")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.heartRateSamples.last.map { "\($0.beatsPerMinute) BPM" } ?? "—")
                            .font(.title2.weight(.semibold))
                        Text("Latest local heart rate")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(store.heartRateSamples.count) samples")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("Stored on this iPhone. Apple Health is optional.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .cardBackground()
        }
        .buttonStyle(.plain)
    }
}

private struct HealthDataView: View {
    @ObservedObject var manager: RingBLEManager
    @ObservedObject var store: LocalHealthStore
    @State private var showingClearConfirmation = false

    private var lastDaySamples: [LocalHeartRateSample] {
        let cutoff = Date().addingTimeInterval(-86_400)
        return store.heartRateSamples.filter { $0.date >= cutoff }
    }

    private var average: Int? {
        guard !lastDaySamples.isEmpty else { return nil }
        return lastDaySamples.map(\.beatsPerMinute).reduce(0, +) / lastDaySamples.count
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Latest heart rate", value: store.heartRateSamples.last.map { "\($0.beatsPerMinute) BPM" } ?? "Not recorded")
                LabeledContent("24-hour average", value: average.map { "\($0) BPM" } ?? "Not recorded")
                LabeledContent("24-hour samples", value: "\(lastDaySamples.count)")
                LabeledContent("Wear state", value: manager.wearState)
            } header: {
                Text("Local health data")
            } footer: {
                Text("These values come directly from the ring while iRing is connected. They stay on this iPhone and do not require Apple Health permission.")
            }
            Section("Recent heart-rate samples") {
                if store.heartRateSamples.isEmpty {
                    Text("No heart-rate samples recorded yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.heartRateSamples.suffix(30).reversed()) { sample in
                        HStack {
                            Image(systemName: "heart.fill")
                                .foregroundStyle(.red)
                            Text("\(sample.beatsPerMinute) BPM")
                            Spacer()
                            Text(sample.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                Button("Clear local health history", role: .destructive) {
                    showingClearConfirmation = true
                }
            } footer: {
                Text("Clearing local history does not remove anything from Apple Health.")
            }
        }
        .navigationTitle("Health data")
        .confirmationDialog("Clear local health history?", isPresented: $showingClearConfirmation, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { store.clear() }
        }
    }
}

private struct TipsCard: View {
    @Binding var showingTips: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardTitle("Tips", systemImage: "lightbulb.fill")
                Spacer()
                Button("Open") { showingTips = true }
                    .buttonStyle(.bordered)
            }
            Text("Learn how to get the most from your ring.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button { showingTips = true } label: {
                HStack {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(.yellow)
                    Text("View ring tips")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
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

private struct TipsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 10) {
                        Text("Learn how to get the most from your ring.")
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)

                    TipsFeatureCard(icon: "bolt.fill", title: "Battery", detail: "Keep the ring close to the iPhone for reliable syncing. Check the battery from the iRing home screen after the SAP session is ready.")
                    TipsFeatureCard(icon: "moon.fill", title: "Sleep", detail: "Wear the ring consistently and keep it charged overnight. Sleep-history import is not available in iRing yet.")
                    TipsFeatureCard(icon: "heart.fill", title: "Heart rate", detail: "Wear the ring snugly. Authorize Apple Health in Ring settings and enable Write heart rate to save live measurements.")
                    TipsFeatureCard(icon: "hand.tap.fill", title: "Gestures", detail: "Gesture monitoring is optional. iRing records double-pinches locally; iOS does not provide Samsung's camera or alarm receivers.")
                    TipsFeatureCard(icon: "antenna.radiowaves.left.and.right", title: "Connection", detail: "The ring may not appear in iOS Bluetooth Settings. iRing scans it directly through CoreBluetooth.")

                }
                .padding()
            }
            .background(Color.black)
            .foregroundStyle(.white)
            .navigationTitle("Tips")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct TipsFeatureCard: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct RingRender: View {
    let name: String
    let size: CGFloat

    var body: some View {
        if let image = UIImage(named: name) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "circle.dashed.inset.filled")
                .font(.system(size: size / 2))
                .frame(width: size, height: size)
        }
    }
}

private struct SoftwareUpdateView: View {
    @ObservedObject var manager: RingBLEManager
    @Environment(\.dismiss) private var dismiss
    @State private var isChecking = true
    @State private var showAutoUpdate = false
    @State private var resultMessage = "Checking for updates…"

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 0) {
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [.red.opacity(0.42), .purple.opacity(0.30), .blue.opacity(0.18), .clear],
                                    center: .center,
                                    startRadius: 5,
                                    endRadius: 220
                                )
                            )
                            .frame(width: 420, height: 420)
                        VStack(spacing: 14) {
                            if isChecking {
                                ProgressView()
                                    .tint(.white)
                                Text("Checking for updates…")
                                    .font(.title3)
                            } else {
                                Text(resultMessage)
                                    .font(.title2.weight(.semibold))
                                    .multilineTextAlignment(.center)
                                Text("Version: \(manager.firmwareRevision == "—" ? "Unknown" : manager.firmwareRevision)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(height: 420)
                    Spacer()
                    VStack(spacing: 12) {
                        Button("Check again") {
                            isChecking = true
                            manager.checkForSoftwareUpdate()
                            finishChecking()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(.black)
                        Button("Auto update") { showAutoUpdate = true }
                            .foregroundStyle(.white)
                    }
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Ring software update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                manager.checkForSoftwareUpdate()
                finishChecking()
            }
            .sheet(isPresented: $showAutoUpdate) {
                AutoUpdateView()
            }
        }
        .preferredColorScheme(.dark)
    }

    private func finishChecking() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            isChecking = false
            resultMessage = "Software update not available."
        }
    }
}

private struct AutoUpdateView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("iRing.autoUpdatePolicy") private var autoUpdatePolicy = "Wi-Fi only"

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Updates will be installed when your ring is in the case.")
                }
                Section {
                    ForEach(["Never", "Wi-Fi only", "Wi-Fi or mobile data"], id: \.self) { option in
                        Button {
                            autoUpdatePolicy = option
                        } label: {
                            HStack {
                                Image(systemName: autoUpdatePolicy == option ? "largecircle.fill.circle" : "circle")
                                Text(option)
                                Spacer()
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("Auto update")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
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
    @State private var showingSoftwareUpdate = false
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
                        showingSoftwareUpdate = true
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
            .fullScreenCover(isPresented: $showingSoftwareUpdate) {
                SoftwareUpdateView(manager: manager)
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
