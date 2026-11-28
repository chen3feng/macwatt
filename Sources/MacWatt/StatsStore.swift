import Foundation
import Combine

/// Integrates power samples into energy totals and keeps a short rolling history
/// for the chart. Persists to ~/Library/Application Support/MacWatt/stats.json.
final class StatsStore: ObservableObject {
    @Published private(set) var samples: [PowerSample] = []
    @Published private(set) var todayWh: Double = 0
    @Published private(set) var lifetimeWh: Double = 0

    private struct Persisted: Codable {
        var version: Int = 1
        var daily: [String: Double] = [:]
        var samples: [PowerSample] = []
    }

    private var daily: [String: Double] = [:]
    private var lastSample: PowerSample?
    private var lastStoredAt: TimeInterval?
    private var unsavedChanges = 0

    private let url: URL
    private let dayKeyFormatter: DateFormatter
    private let sampleSpacing: TimeInterval = 5
    private let historyWindow: TimeInterval = 4 * 60 * 60  // 4 hours

    init(directory: URL? = nil) {
        let dir = directory ?? Self.defaultDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("stats.json")

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        dayKeyFormatter = formatter

        load()
    }

    static var defaultDirectory: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MacWatt", isDirectory: true)
    }

    // MARK: - Ingestion

    func ingest(_ snapshot: BatterySnapshot) {
        guard snapshot.hasBattery else { return }

        let sample = PowerSample(
            t: snapshot.timestamp.timeIntervalSince1970,
            sys: max(0, snapshot.systemWatts),
            bat: snapshot.batteryWatts,
            wall: max(0, snapshot.wallWatts),
            pct: snapshot.percent
        )

        if let last = lastSample {
            let dt = sample.t - last.t
            // Integrate with the trapezoid rule; ignore gaps (sleep, app restart).
            if dt > 0, dt < 120 {
                let wh = (last.sys + sample.sys) / 2 * dt / 3600
                if wh > 0 {
                    let key = dayKeyFormatter.string(from: Date(timeIntervalSince1970: last.t))
                    daily[key, default: 0] += wh
                    unsavedChanges += 1
                }
            }
        }
        lastSample = sample

        if let lastStored = lastStoredAt, sample.t - lastStored < sampleSpacing, !samples.isEmpty {
            // Keep one point per `sampleSpacing`; refresh the most recent one in place.
            samples[samples.count - 1] = sample
        } else {
            samples.append(sample)
            lastStoredAt = sample.t
        }

        trimHistory()
        recompute()

        if unsavedChanges >= 12 {
            save()
        }
    }

    // MARK: - Queries

    /// Battery charge rate in percent per minute over the last 20 minutes.
    func percentRate() -> Double? {
        let cutoff = Date().addingTimeInterval(-20 * 60).timeIntervalSince1970
        let recent = samples.filter { $0.t >= cutoff }
        guard let first = recent.first, let last = recent.last else { return nil }
        let minutes = (last.t - first.t) / 60
        guard minutes >= 1 else { return nil }
        return Double(last.pct - first.pct) / minutes
    }

    func chartSamples(minutes: Double = 60, maxPoints: Int = 140) -> [PowerSample] {
        let cutoff = Date().addingTimeInterval(-minutes * 60).timeIntervalSince1970
        let recent = samples.filter { $0.t >= cutoff }
        guard recent.count > maxPoints else { return recent }

        let step = max(1, Int(ceil(Double(recent.count) / Double(maxPoints))))
        var result = stride(from: 0, to: recent.count, by: step).map { recent[$0] }
        if let last = recent.last, result.last?.t != last.t {
            result.append(last)
        }
        return result
    }

    // MARK: - Preview

    /// Fills the chart with synthetic data for offscreen rendering. Never saved.
    func seedPreviewSamples() {
        guard samples.count < 2 else { return }
        let now = Date().timeIntervalSince1970
        var seeded: [PowerSample] = []
        for index in stride(from: 60, through: 0, by: -1) {
            let t = now - Double(index) * 60
            let base = 62 + 20 * sin(Double(index) / 6.0) + Double((index * 37) % 9)
            seeded.append(PowerSample(t: t, sys: max(5, base), bat: -4, wall: 60, pct: 100))
        }
        samples = seeded
        todayWh = seeded.reduce(0) { $0 + $1.sys } / 60
        lifetimeWh = max(lifetimeWh, 1234)
    }

    // MARK: - Persistence

    func reset() {
        daily = [:]
        samples = []
        lastSample = nil
        lastStoredAt = nil
        unsavedChanges = 0
        recompute()
        save()
    }

    func save() {
        let payload = Persisted(version: 1, daily: daily, samples: samples)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.withoutEscapingSlashes]
            let data = try encoder.encode(payload)
            try data.write(to: url, options: .atomic)
            unsavedChanges = 0
        } catch {
            NSLog("MacWatt: failed to save statistics: \(error)")
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        guard let payload = try? JSONDecoder().decode(Persisted.self, from: data) else { return }

        daily = payload.daily
        samples = payload.samples
        lastSample = samples.last
        lastStoredAt = samples.last?.t
        trimHistory()
        recompute()
    }

    // MARK: - Internal

    private func trimHistory() {
        let cutoff = Date().addingTimeInterval(-historyWindow).timeIntervalSince1970
        if let index = samples.firstIndex(where: { $0.t >= cutoff }) {
            if index > 0 { samples.removeFirst(index) }
        } else {
            samples.removeAll()
        }
    }

    private func recompute() {
        let todayKey = dayKeyFormatter.string(from: Date())
        todayWh = daily[todayKey] ?? 0
        lifetimeWh = daily.values.reduce(0, +)
    }
}
