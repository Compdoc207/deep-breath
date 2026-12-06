import AppKit
import SwiftUI

struct AppCandidate: Identifiable {
    enum Group { case idle, recent, unseen, protected }

    let id: pid_t
    let name: String
    let bundleID: String?
    let icon: NSImage?
    let footprint: UInt64
    let lastSeen: Date?
    let group: Group
    let protectedBy: KeepList.Entry?
    var selected: Bool
    let app: NSRunningApplication
}

struct RunItem: Identifiable {
    enum State { case pending, quitting, quit, practice, waiting }
    let id: pid_t
    let name: String
    let footprint: UInt64
    var state: State
}

struct BreathResult {
    let before: MemorySnapshot
    let after: MemorySnapshot
    let practice: Bool
    let items: [RunItem]
    let protectedNames: [String]

    var quit: [RunItem] { items.filter { $0.state == .quit } }
    var waiting: [RunItem] { items.filter { $0.state == .waiting } }
    var wouldQuit: [RunItem] { items.filter { $0.state == .practice } }
    var freed: UInt64 { before.used > after.used ? before.used - after.used : 0 }

    /// Plain results: what was done, not what might happen.
    var whatIDid: [(text: String, needsYou: Bool)] {
        var lines: [(text: String, needsYou: Bool)] = []
        func names(_ list: [RunItem]) -> String { list.map(\.name).joined(separator: ", ") }
        func total(_ list: [RunItem]) -> String { Fmt.gbLabel(list.reduce(0) { $0 + $1.footprint }) }

        if practice {
            lines.append(("Practice run: nothing was quit. Turn practice off in Rules to quit for real.", false))
            if !wouldQuit.isEmpty {
                lines.append(("Would have quit \(wouldQuit.count) app\(wouldQuit.count == 1 ? "" : "s"): \(names(wouldQuit)), using \(total(wouldQuit))", false))
            }
        } else if !quit.isEmpty {
            lines.append(("Quit \(quit.count) idle app\(quit.count == 1 ? "" : "s"): \(names(quit))", false))
            lines.append(("They were using \(total(quit)) between them", false))
        }
        if items.isEmpty {
            lines.append(("Nothing was ticked, so nothing was quit. Memory was measured again.", false))
        }
        for w in waiting {
            lines.append(("\(w.name) is waiting on you: it did not close, most likely to ask about saving", true))
        }
        if !protectedNames.isEmpty {
            let shown = protectedNames.prefix(6).joined(separator: ", ")
            let more = protectedNames.count > 6 ? " and \(protectedNames.count - 6) more" : ""
            lines.append(("Kept \(shown)\(more) running, as protected apps", false))
        }
        return lines
    }
}

enum Stage: Equatable {
    case home, preparing, preview, running, settling(Int), breathing, results
}

@MainActor
final class BreathEngine: ObservableObject {
    @Published var stage: Stage = .home
    @Published var candidates: [AppCandidate] = []
    @Published var runItems: [RunItem] = []
    @Published var result: BreathResult?
    /// During a run the gauge shows this, easing down as apps close.
    @Published var liveUsed: UInt64?
    /// The Stoic reflection for this breath: a new one each time, shown while memory recovers.
    @Published var reflection: Reflection?
    /// When the guided breath began, if it is on for this breath.
    @Published var breathStart: Date?
    @Published var breathSkipped = false

    let monitor: MemoryMonitor
    let keepList: KeepList
    let settings: BreathSettings
    let stats: LifetimeStats
    let history: MemoryHistory
    let journal: Journal

    init(monitor: MemoryMonitor, keepList: KeepList, settings: BreathSettings, stats: LifetimeStats,
         history: MemoryHistory, journal: Journal) {
        self.monitor = monitor
        self.keepList = keepList
        self.settings = settings
        self.stats = stats
        self.history = history
        self.journal = journal
    }

    var isBusy: Bool {
        switch stage {
        case .preparing, .running, .settling, .breathing: return true
        default: return false
        }
    }

    // MARK: Inhale (preview)

    func inhale() async {
        guard !isBusy else { return }
        stage = .preparing
        result = nil

        let myPid = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != myPid
        }
        var bundles: [pid_t: String] = [:]
        for app in apps {
            if let url = app.bundleURL { bundles[app.processIdentifier] = url.path }
        }
        let bundlePaths = bundles
        let footprints = await Task.detached(priority: .userInitiated) {
            FootprintReader.footprints(bundles: bundlePaths)
        }.value

        let now = Date()
        let cutoff = now.addingTimeInterval(-Double(settings.idleMinutes) * 60)
        let tracker = ActivityTracker.shared
        let watchedLongEnough = tracker.trackingStarted < cutoff

        candidates = apps.map { app -> AppCandidate in
            let name = app.localizedName ?? app.bundleIdentifier ?? "App"
            let protectedBy = keepList.protecting(name: name, bundleID: app.bundleIdentifier)
            let seen = tracker.lastSeen(app)
            let group: AppCandidate.Group
            if protectedBy != nil {
                group = .protected
            } else if let seen {
                group = seen < cutoff ? .idle : .recent
            } else if watchedLongEnough || (app.launchDate.map { $0 > tracker.trackingStarted && $0 < cutoff } ?? false) {
                // Not in front once in a watch longer than the idle time.
                group = .idle
            } else {
                group = .unseen
            }
            return AppCandidate(id: app.processIdentifier,
                                name: name,
                                bundleID: app.bundleIdentifier,
                                icon: app.icon,
                                footprint: footprints[app.processIdentifier] ?? 0,
                                lastSeen: seen,
                                group: group,
                                protectedBy: protectedBy,
                                selected: group == .idle,
                                app: app)
        }
        .sorted { $0.footprint > $1.footprint }

        stage = .preview
    }

    func cancel() {
        guard !isBusy else { return }
        candidates = []
        stage = .home
    }

    // MARK: Exhale (run)

    func exhale() async {
        guard stage == .preview else { return }
        let chosen = candidates.filter { $0.selected && $0.group != .protected }
        let protectedNames = candidates.filter { $0.group == .protected }.map(\.name)
        let practice = settings.practiceRun
        let before = MemoryReader.read()

        reflection = settings.reflections ? Reflections.next(journal: journal) : nil
        breathSkipped = false
        breathStart = settings.guidedBreath ? Date() : nil
        Chimes.shared.enabled = settings.chimes
        Chimes.shared.start()
        runItems = chosen.map { RunItem(id: $0.id, name: $0.name, footprint: $0.footprint, state: .pending) }
        liveUsed = before.used
        stage = .running

        var quitCount = 0
        for (i, candidate) in chosen.enumerated() {
            runItems[i].state = .quitting
            if practice {
                try? await Task.sleep(nanoseconds: 450_000_000)
                runItems[i].state = .practice
                continue
            }
            let app = candidate.app
            if !app.isTerminated {
                // A normal Quit, the same as Command-Q. Never a force quit.
                _ = app.terminate()
                var waited = 0.0
                while !app.isTerminated && waited < 8 {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    waited += 0.25
                }
            }
            if app.isTerminated {
                runItems[i].state = .quit
                quitCount += 1
                liveUsed = MemoryReader.usedBytes()
            } else {
                runItems[i].state = .waiting
            }
        }

        // Let memory settle before measuring again.
        if quitCount > 0 {
            for s in stride(from: 10, to: 0, by: -1) {
                stage = .settling(s)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                liveUsed = MemoryReader.usedBytes()
            }
        }

        // Finish the guided breath before the results.
        if let start = breathStart {
            while !breathSkipped && Date().timeIntervalSince(start) < BreathPattern.total {
                if stage != .breathing { stage = .breathing }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        breathStart = nil

        monitor.refresh()
        let after = MemoryReader.read()
        let finished = BreathResult(before: before, after: after, practice: practice,
                                    items: runItems, protectedNames: protectedNames)
        if !practice {
            stats.record(reclaimed: finished.freed, appsQuit: quitCount)
            history.markBreath(freed: finished.freed)
        }
        result = finished
        liveUsed = nil
        stage = .results

        Chimes.shared.finish()
        if !finished.waiting.isEmpty {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            Chimes.shared.needsYou()
        }
    }

    func skipBreath() {
        breathSkipped = true
    }

    func done() {
        reflection = nil
        candidates = []
        runItems = []
        stage = .home
    }
}
