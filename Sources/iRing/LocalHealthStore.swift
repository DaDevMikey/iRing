import Foundation

struct LocalHeartRateSample: Codable, Identifiable {
    let id: UUID
    let beatsPerMinute: Int
    let date: Date
}

final class LocalHealthStore: ObservableObject {
    @Published private(set) var heartRateSamples: [LocalHeartRateSample] = []

    private static let storageKey = "iRing.localHealth.heartRateSamples"

    init() {
        load()
    }

    func recordHeartRate(_ beatsPerMinute: Int, at date: Date = Date()) {
        guard (30...240).contains(beatsPerMinute) else { return }
        if let latest = heartRateSamples.last,
           latest.beatsPerMinute == beatsPerMinute,
           date.timeIntervalSince(latest.date) < 10 {
            return
        }
        heartRateSamples.append(LocalHeartRateSample(id: UUID(), beatsPerMinute: beatsPerMinute, date: date))
        if heartRateSamples.count > 5_000 {
            heartRateSamples.removeFirst(heartRateSamples.count - 5_000)
        }
        persist()
    }

    func clear() {
        heartRateSamples.removeAll()
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let samples = try? JSONDecoder().decode([LocalHeartRateSample].self, from: data) else { return }
        heartRateSamples = samples.sorted { $0.date < $1.date }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(heartRateSamples) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
