import Foundation
import AppKit

struct MemorySample: Codable, Identifiable {
    var date: Date
    var usedGB: Double
    var id: Date { date }
}

struct BreathMark: Codable, Identifiable {
    var date: Date
    var freedGB: Double
    var id: Date { date }
}

/// Memory used, sampled once a minute and kept for 24 hours, with each breath marked.
final class MemoryHistory: ObservableObject {
    @Published private(set) var samples: [MemorySample] = []
    @Published private(set) var breaths: [BreathMark] = []

    private struct Saved: Codable {
        var samples: [MemorySample]
        var breaths: [BreathMark]
    }
    private let file = "history.json"
    private var timer: Timer?

    init() {
        if let saved = LocalStore.load(Saved.self, from: file) {
            samples = saved.samples
            breaths = saved.breaths
        }
        record()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.record()
        }
    }

    func record() {
        samples.append(MemorySample(date: Date(), usedGB: Double(MemoryReader.usedBytes()) / Fmt.gib))
        trimAndSave()
    }

    func markBreath(freed: UInt64) {
        breaths.append(BreathMark(date: Date(), freedGB: Double(freed) / Fmt.gib))
        trimAndSave()
    }

    var todaySamples: [MemorySample] {
        let start = Calendar.current.startOfDay(for: Date())
        return samples.filter { $0.date >= start }
    }

    var todayBreaths: [BreathMark] {
        let start = Calendar.current.startOfDay(for: Date())
        return breaths.filter { $0.date >= start }
    }

    private func trimAndSave() {
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        samples.removeAll { $0.date < cutoff }
        breaths.removeAll { $0.date < cutoff }
        LocalStore.save(Saved(samples: samples, breaths: breaths), to: file)
    }
}

struct GrowingApp: Identifiable {
    let id: String
    let name: String
    let growth: UInt64
    let since: Date
}

/// Watches each app's footprint every 5 minutes and flags apps that have grown by 1 GB or more
/// since their lowest point today: usually the real cause of a slow afternoon.
final class GrowthWatcher: ObservableObject {
    @Published private(set) var growing: [GrowingApp] = []

    static let threshold: UInt64 = 1 << 30
    private var baseline: [String: (date: Date, bytes: UInt64)] = [:]
    private var day = Calendar.current.startOfDay(for: Date())
    private var timer: Timer?

    init() {
        scan()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.scan()
        }
    }

    func scan() {
        let today = Calendar.current.startOfDay(for: Date())
        if today != day {
            day = today
            baseline = [:]
        }
        var bundles: [pid_t: String] = [:]
        var names: [pid_t: [String]] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let url = app.bundleURL else { continue }
            bundles[app.processIdentifier] = url.path
            names[app.processIdentifier] = [app.bundleIdentifier ?? url.path, app.localizedName ?? "App"]
        }
        let paths = bundles
        let labels = names
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let watcher = self else { return }
            let footprints = FootprintReader.footprints(bundles: paths)
            DispatchQueue.main.async { watcher.apply(footprints, labels: labels) }
        }
    }

    private func apply(_ footprints: [pid_t: UInt64], labels: [pid_t: [String]]) {
        let now = Date()
        var result: [GrowingApp] = []
        var seen = Set<String>()
        for (pid, bytes) in footprints {
            guard let label = labels[pid], label.count == 2 else { continue }
            let key = label[0], name = label[1]
            seen.insert(key)
            if let base = baseline[key] {
                if bytes < base.bytes {
                    baseline[key] = (now, bytes)
                } else if bytes - base.bytes >= Self.threshold {
                    result.append(GrowingApp(id: key, name: name, growth: bytes - base.bytes, since: base.date))
                }
            } else {
                baseline[key] = (now, bytes)
            }
        }
        baseline = baseline.filter { seen.contains($0.key) }
        growing = result.sorted { $0.growth > $1.growth }
    }
}
