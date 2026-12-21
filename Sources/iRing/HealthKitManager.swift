import Foundation
import HealthKit

final class HealthKitManager: ObservableObject {
    @Published private(set) var isAvailable = HKHealthStore.isHealthDataAvailable()
    @Published private(set) var isAuthorized = false
    @Published private(set) var status = "Apple Health is not connected."
    @Published private(set) var lastSavedAt: Date?
    @Published var writeHeartRate: Bool {
        didSet { UserDefaults.standard.set(writeHeartRate, forKey: Self.writeHeartRateKey) }
    }

    private let store = HKHealthStore()
    private let heartRateType = HKQuantityType.quantityType(forIdentifier: .heartRate)
    private var lastSavedValue: Int?
    private var lastSavedDate: Date?

    private static let writeHeartRateKey = "iRing.healthKit.writeHeartRate"

    init() {
        writeHeartRate = UserDefaults.standard.bool(forKey: Self.writeHeartRateKey)
        guard isAvailable, let heartRateType else {
            status = "Apple Health is unavailable on this device."
            return
        }
        isAuthorized = store.authorizationStatus(for: heartRateType) == .sharingAuthorized
        if isAuthorized {
            status = "Authorized; heart-rate writes are \(writeHeartRate ? "on" : "off")."
        }
    }

    func requestAuthorization() {
        guard isAvailable, let heartRateType else {
            status = "Apple Health is unavailable on this device."
            return
        }
        status = "Requesting Apple Health permission…"
        store.requestAuthorization(toShare: [heartRateType], read: []) { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isAuthorized = success && self.store.authorizationStatus(for: heartRateType) == .sharingAuthorized
                if self.isAuthorized {
                    self.status = "Authorized; enable heart-rate writes when ready."
                } else {
                    self.status = error.map { self.describe($0) }
                        ?? "Apple Health permission was not granted."
                }
            }
        }
    }

    func saveHeartRate(_ beatsPerMinute: Int) {
        guard writeHeartRate, isAuthorized, let heartRateType else { return }
        guard (30...240).contains(beatsPerMinute) else {
            status = "Ignored invalid heart-rate value."
            return
        }

        let now = Date()
        if lastSavedValue == beatsPerMinute,
           let lastSavedDate,
           now.timeIntervalSince(lastSavedDate) < 30 {
            return
        }

        let quantity = HKQuantity(
            unit: HKUnit.count().unitDivided(by: .minute()),
            doubleValue: Double(beatsPerMinute)
        )
        let sample = HKQuantitySample(
            type: heartRateType,
            quantity: quantity,
            start: now,
            end: now,
            metadata: [HKMetadataKeyDeviceName: "Samsung Galaxy Ring"]
        )
        store.save(sample) { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if success {
                    self.lastSavedValue = beatsPerMinute
                    self.lastSavedDate = now
                    self.lastSavedAt = now
                    self.status = "Saved \(beatsPerMinute) BPM to Apple Health."
                } else {
                    self.status = error.map { self.describe($0) }
                        ?? "Apple Health write failed."
                }
            }
        }
    }

    private func describe(_ error: Error) -> String {
        let message = error.localizedDescription
        if message.localizedCaseInsensitiveContains("com.apple.developer.healthkit")
            || message.localizedCaseInsensitiveContains("entitlement") {
            return "This build was signed without the HealthKit entitlement. Reinstall with a signing team/App ID that has HealthKit enabled."
        }
        return "Apple Health operation failed: \(message)"
    }
}
