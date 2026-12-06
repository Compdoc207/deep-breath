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

struct TabCandidate: Identifiable {
    let browser: Browser
    let tab: TabInfo
    var selected: Bool
    var id: String { "\(browser.rawValue)-\(tab.id)" }
}

struct RunItem: Identifiable {
    enum State { case pending, quitting, quit, practice, waiting }
    let id: pid_t
    let name: String
    let footprint: UInt64
    var state: State
    /// A browser's stale tabs rather than an app.
    var isTabs = false
    var detail = ""
}

struct BreathResult {
    let before: MemorySnapshot
    let after: MemorySnapshot
    let practice: Bool
    let items: [RunItem]
    let protectedNames: [String]
    var tabsBefore: Int? = nil
    var tabsAfter: Int? = nil
    var windowsBefore: Int? = nil
    var windowsAfter: Int? = nil
    var tabLines: [(text: String, needsYou: Bool)] = []

    private var apps: [RunItem] { items.filter { !$0.isTabs } }
    var quit: [RunItem] { apps.filter { $0.state == .quit } }
    var waiting: [RunItem] { apps.filter { $0.state == .waiting } }
    var wouldQuit: [RunItem] { apps.filter { $0.state == .practice } }
    var freed: UInt64 { before.used > after.used ? before.used - after.used : 0 }

    /// Plain results: what was done, not what might happen.
    var whatIDid: [(text: String, needsYou: Bool)] {
        var lines: [(text: String, needsYou: Bool)] = tabLines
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
    @Published var tabCandidates: [TabCandidate] = []
    @Published var runItems: [RunItem] = []
    @Published var result: BreathResult?
    /// During a run the gauge shows this, easing down as apps close.
    @Published var liveUsed: UInt64?
    /// The Stoic reflection for this breath: a new one each time, shown while memory recovers.
    @Published var reflection: Reflection?
    /// When the guided breath began, if it is on for this breath.
    @Published var breathStart: Date?
    @Published var breathSkipped = false
    /// The result of the last "Close stale tabs" from Home or the menu bar.
    @Published var tabMessage: String?
    @Published var closingTabs = false

    let monitor: MemoryMonitor
    let keepList: KeepList
    let settings: BreathSettings
    let stats: LifetimeStats
    let history: MemoryHistory
    let journal: Journal
    let tabs: BrowserTabs

    init(monitor: MemoryMonitor, keepList: KeepList, settings: BreathSettings, stats: LifetimeStats,
         history: MemoryHistory, journal: Journal, tabs: BrowserTabs) {
        self.tabs = tabs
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

        tabs.refresh()
        tabCandidates = tabs.connected.flatMap { browser in
            tabs.staleTabs(browser).map { TabCandidate(browser: browser, tab: $0, selected: true) }
        }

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
        tabCandidates = []
        stage = .home
    }

    // MARK: Exhale (run)

    func exhale() async {
        guard stage == .preview else { return }
        let chosen = candidates.filter { $0.selected && $0.group != .protected }
        let protectedNames = candidates.filter { $0.group == .protected }.map(\.name)
        let practice = settings.practiceRun
        let before = MemoryReader.read()
        let hadTabs = !tabs.connected.isEmpty
        let tabsBefore = hadTabs ? tabs.totalTabs : nil
        let windowsBefore = hadTabs ? tabs.totalWindows : nil

        // Stale tabs first, one job per browser; then idle apps.
        var tabJobs: [(Browser, [Int])] = []
        for browser in Browser.allCases {
            let ids = tabCandidates.filter { $0.selected && $0.browser == browser }.map(\.tab.id)
            if !ids.isEmpty { tabJobs.append((browser, ids)) }
        }

        reflection = settings.reflections ? Reflections.next(journal: journal) : nil
        breathSkipped = false
        breathStart = settings.guidedBreath ? Date() : nil
        Chimes.shared.enabled = settings.chimes
        Chimes.shared.start()
        var items: [RunItem] = []
        for (i, job) in tabJobs.enumerated() {
            let count = job.1.count
            items.append(RunItem(id: pid_t(-(i + 1)), name: job.0.name, footprint: 0, state: .pending,
                                 isTabs: true, detail: "\(count) stale tab\(count == 1 ? "" : "s")"))
        }
        for c in chosen {
            items.append(RunItem(id: c.id, name: c.name, footprint: c.footprint, state: .pending))
        }
        runItems = items
        liveUsed = before.used
        stage = .running

        var tabLines: [(text: String, needsYou: Bool)] = []
        var closedTabs = 0, closedWindows = 0
        var closedPerBrowser: [String] = []
        for (i, job) in tabJobs.enumerated() {
            let (browser, ids) = job
            runItems[i].state = .quitting
            if practice {
                try? await Task.sleep(nanoseconds: 450_000_000)
                runItems[i].state = .practice
                runItems[i].detail = "Would close \(ids.count) tab\(ids.count == 1 ? "" : "s")"
                closedPerBrowser.append("\(ids.count) in \(browser.name)")
                closedTabs += ids.count
                continue
            }
            if let r = await tabs.close(browser, tabIds: ids) {
                runItems[i].state = .quit
                runItems[i].detail = "Closed \(r.tabs) tab\(r.tabs == 1 ? "" : "s")" + (r.windows > 0 ? " in \(r.windows) window\(r.windows == 1 ? "" : "s")" : "")
                closedTabs += r.tabs
                closedWindows += r.windows
                closedPerBrowser.append("\(r.tabs) in \(browser.name)")
                liveUsed = MemoryReader.usedBytes()
            } else {
                runItems[i].state = .waiting
                runItems[i].detail = "did not answer, so its tabs stayed open"
                tabLines.append(("\(browser.name) did not answer, so its tabs stayed open. Check the extension is on.", true))
            }
        }
        if !tabJobs.isEmpty {
            let breakdown = closedPerBrowser.count > 1 ? ": " + closedPerBrowser.joined(separator: ", ") : " in " + tabJobs[0].0.name
            if practice {
                tabLines.insert(("Would have closed \(closedTabs) stale tab\(closedTabs == 1 ? "" : "s")\(breakdown)", false), at: 0)
            } else if closedTabs > 0 {
                let win = closedWindows > 0 ? " and \(closedWindows) empty window\(closedWindows == 1 ? "" : "s")" : ""
                tabLines.insert(("Closed \(closedTabs) stale tab\(closedTabs == 1 ? "" : "s")\(win)\(breakdown)", false), at: 0)
                tabLines.append(("Command-Shift-T in the browser reopens a tab closed by mistake", false))
            }
        } else if !hadTabs && Browser.allCases.contains(where: { $0.isInstalledOnMac }) {
            tabLines.append(("Tab cleanup is not set up yet. Set it up in Rules to close stale tabs too.", false))
        }

        var quitCount = 0
        let offset = tabJobs.count
        for (j, candidate) in chosen.enumerated() {
            let i = offset + j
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
        let freedSomething = quitCount > 0 || (!practice && closedTabs > 0)

        // Let memory settle before measuring again.
        if freedSomething {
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
        tabs.refresh()
        var finished = BreathResult(before: before, after: after, practice: practice,
                                    items: runItems, protectedNames: protectedNames)
        finished.tabsBefore = tabsBefore
        finished.windowsBefore = windowsBefore
        finished.tabsAfter = hadTabs ? (practice ? tabsBefore : tabs.totalTabs) : nil
        finished.windowsAfter = hadTabs ? (practice ? windowsBefore : tabs.totalWindows) : nil
        finished.tabLines = tabLines
        if !practice {
            stats.record(reclaimed: finished.freed, appsQuit: quitCount, tabsClosed: closedTabs)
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

    /// Stale tabs per connected browser, for the quick close.
    var staleTabCounts: [(Browser, Int)] {
        tabs.connected.map { ($0, tabs.staleTabs($0).count) }.filter { $0.1 > 0 }
    }

    /// Closes every stale tab now, without a full breath.
    func closeStaleTabsNow() async {
        guard !isBusy, !closingTabs else { return }
        closingTabs = true
        tabs.refresh()
        var parts: [String] = []
        var total = 0
        var windows = 0
        for browser in tabs.connected {
            let ids = tabs.staleTabs(browser).map(\.id)
            guard !ids.isEmpty else { continue }
            if let r = await tabs.close(browser, tabIds: ids) {
                total += r.tabs
                windows += r.windows
                parts.append("\(r.tabs) in \(browser.name)")
            } else {
                parts.append("\(browser.name) did not answer")
            }
        }
        if total > 0 {
            stats.addTabsClosed(total)
            let win = windows > 0 ? " and \(windows) empty window\(windows == 1 ? "" : "s")" : ""
            tabMessage = "Closed \(total) stale tab\(total == 1 ? "" : "s")\(win): \(parts.joined(separator: ", ")). Command-Shift-T reopens one."
            Chimes.shared.enabled = settings.chimes
            Chimes.shared.finish()
        } else {
            tabMessage = parts.isEmpty ? "No stale tabs to close right now." : parts.joined(separator: ", ")
        }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        tabs.refresh()
        closingTabs = false
    }

    func skipBreath() {
        breathSkipped = true
    }

    func done() {
        reflection = nil
        candidates = []
        tabCandidates = []
        runItems = []
        stage = .home
    }
}
