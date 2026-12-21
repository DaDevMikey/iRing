import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var manager = RingBLEManager()
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    RingOverviewCard(manager: manager)
                    ConnectionCard(manager: manager)
                    BatteryCard(manager: manager)
                    HeartRateCard(manager: manager)
                    GestureCard(manager: manager)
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
                SettingsView(manager: manager)
            }
        }
    }
}

private struct RingOverviewCard: View {
    @ObservedObject var manager: RingBLEManager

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
                manager.isConnected ? manager.disconnect() : manager.scanAndConnect()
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
                    Button("Reconnect") { manager.scanAndConnect() }
                    Button("Disconnect", role: .destructive) { manager.disconnect() }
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
