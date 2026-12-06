import SwiftUI
import AppKit
import Charts

struct MainView: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var monitor: MemoryMonitor
    @EnvironmentObject private var keepList: KeepList
    @EnvironmentObject private var settings: BreathSettings
    @EnvironmentObject private var journal: Journal
    @EnvironmentObject private var tabs: BrowserTabs
    @EnvironmentObject private var sweep: SweepEngine
    @EnvironmentObject private var sweepStore: SweepStore
    @State private var showRules = false
    @State private var showJournal = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairrule()
            Group {
                if sweep.active {
                    SweepView()
                } else {
                switch engine.stage {
                case .home: HomeView()
                case .preparing: PreparingView()
                case .preview: PreviewView()
                case .running, .settling, .breathing: RunningView()
                case .results: ResultsView()
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 900, minHeight: 700)
        .background(Paper.bg)
        .foregroundStyle(Paper.ink)
        .preferredColorScheme(.light)
        .tint(Paper.moss)
        .sheet(isPresented: $showRules) {
            RulesView().environmentObject(keepList).environmentObject(settings).environmentObject(tabs)
                .environmentObject(sweepStore)
        }
        .sheet(isPresented: $showJournal) {
            JournalView().environmentObject(journal)
        }
        .onAppear {
            if Bundle.main.bundleIdentifier == nil, let url = ResourceLocator.url("AppIcon.png") {
                NSApp.applicationIconImage = NSImage(contentsOf: url)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            LogoMark().frame(width: 27, height: 30)
            Text("Deep Breath").font(Typeface.heading(24)).tracking(-0.48)
            Spacer()
            Text(stateText).font(Typeface.body(13)).foregroundStyle(Paper.stone)
            Button("Journal") { showJournal = true }
                .buttonStyle(PaperButtonStyle(compact: true))
                .disabled(engine.isBusy || sweep.active)
            Button("Rules") { showRules = true }
                .buttonStyle(PaperButtonStyle(compact: true))
                .disabled(engine.isBusy || sweep.active)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
    }

    private var stateText: String {
        if sweep.active {
            switch sweep.stage {
            case .homes: return "Picking homes"
            case .cards: return sweep.isLearningRun ? "Learning run" : "Needs you"
            case .roundDone: return "Round done"
            case .clash: return "Same name"
            case .results: return "Swept"
            default: return "Sweeping"
            }
        }
        switch engine.stage {
        case .home: return "Ready"
        case .preparing: return "Looking at what is open"
        case .preview: return "Inhale"
        case .running: return "Exhale"
        case .settling: return "Letting memory settle"
        case .breathing: return "Breathing"
        case .results: return engine.result?.practice == true ? "Practice run done" : "After a breath"
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var monitor: MemoryMonitor
    @EnvironmentObject private var settings: BreathSettings
    @EnvironmentObject private var keepList: KeepList
    @EnvironmentObject private var stats: LifetimeStats
    @EnvironmentObject private var journal: Journal
    @EnvironmentObject private var tabs: BrowserTabs
    @EnvironmentObject private var sweep: SweepEngine
    @State private var desktopItems: Int?
    @State private var confirmTabs = false
    @State private var downloadsItems: Int?

    var body: some View {
        let s = monitor.snapshot
        let score = CleanScore.memory(s)
        VStack(spacing: 0) {
            ScrollView {
                HStack(alignment: .top, spacing: 32) {
                    VStack(spacing: 22) {
                        GaugeView(used: s.used, total: s.total, score: score)
                            .frame(width: 230, height: 310)
                        PressureScaleView(pressure: s.pressure, since: monitor.pressureSince, swap: s.swap)
                            .frame(maxWidth: 300)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 24) {
                        StatGrid {
                            StatCell("Clean score", detail: "Memory only for now; the sweep adds the rest later") {
                                VStack(alignment: .leading, spacing: 6) {
                                    BigNumber(text: "\(Int(score.rounded()))", colour: TreeColour.color(score))
                                    GeometryReader { g in
                                        ZStack(alignment: .leading) {
                                            Rectangle().fill(Paper.line)
                                            Rectangle().fill(TreeColour.color(score)).frame(width: g.size.width * score / 100)
                                        }
                                    }
                                    .frame(height: 3)
                                    .animation(.easeOut(duration: 1.2), value: score)
                                }
                            }
                            StatCell("Memory used", detail: "of \(Fmt.gb(s.total, digits: 0)) GB") {
                                BigNumber(text: "\(Fmt.gb(s.used)) GB")
                            }
                            StatCell("Swap in use", detail: s.swap > UInt64(2 * Fmt.gib) ? "over 2 GB, slowing things down" : "on disk") {
                                BigNumber(text: Fmt.gbLabel(s.swap))
                            }
                            StatCell("Running apps", detail: "\(protectedRunning) protected by the keep list") {
                                BigNumber(text: "\(s.runningApps)")
                            }
                            StatCell("Browser tabs", detail: tabsDetail) {
                                BigNumber(text: tabs.connected.isEmpty ? "–" : "\(tabs.totalTabs)")
                            }
                            StatCell("Stale tabs", detail: "not looked at for \(tabs.staleHours) hours") {
                                BigNumber(text: tabs.connected.isEmpty ? "–" : "\(staleCount)")
                            }
                            StatCell("Desktop items", detail: desktopItems.map { $0 > 10 ? "aim for 10 or fewer" : "clear" } ?? "counted after your first sweep") {
                                BigNumber(text: desktopItems.map { "\($0)" } ?? "–")
                            }
                            StatCell("Downloads", detail: downloadsItems == nil ? "counted after your first sweep" : "items waiting to be filed") {
                                BigNumber(text: downloadsItems.map { "\($0)" } ?? "–")
                            }
                        }
                        if !tabs.connected.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Button(engine.closingTabs ? "Closing tabs…" : "Close \(staleCount) stale tab\(staleCount == 1 ? "" : "s")") {
                                    confirmTabs = true
                                }
                                .buttonStyle(PaperButtonStyle(primary: staleCount > 0))
                                .disabled(staleCount == 0 || engine.closingTabs || engine.isBusy)
                                if let msg = engine.tabMessage {
                                    Text(msg).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .confirmationDialog(confirmTitle, isPresented: $confirmTabs) {
                                Button("Close \(staleCount) tab\(staleCount == 1 ? "" : "s")") {
                                    Task { await engine.closeStaleTabsNow() }
                                }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("Not looked at for \(tabs.staleHours) hours. Pinned tabs, tabs playing sound and kept sites stay open. Command-Shift-T reopens a tab.")
                            }
                        }
                        MemoryTimelineView(totalGB: Double(s.total) / Fmt.gib)
                        GrowingAppsView()
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
            }

            Hairrule()
            HStack(spacing: 14) {
                Button("Take a Deep Breath") { Task { await engine.inhale() } }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                Button("Sweep the Desktop") { Task { await sweep.start() } }
                    .buttonStyle(PaperButtonStyle())
                if settings.practiceRun {
                    StatusMark(kind: .needsYou)
                    Text("Practice run: nothing closes.")
                        .font(Typeface.body(13))
                    Button("Go live") { settings.practiceRun = false }
                        .buttonStyle(PaperButtonStyle(compact: true))
                } else {
                    Text("Live: stale tabs close and idle apps quit when you press Exhale. You see the list first.")
                        .font(Typeface.body(13))
                        .foregroundStyle(Paper.stone)
                }
                Spacer()
                if settings.shortcut {
                    Text(HotKey.label).font(Typeface.mono(12)).foregroundStyle(Paper.stone)
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 18)

            Hairrule()
            HStack(spacing: 28) {
                lifetime("Breaths", "\(stats.breaths)")
                lifetime("Reclaimed", Fmt.gbLabel(stats.reclaimedBytes))
                lifetime("Apps quit", "\(stats.appsQuit)")
                lifetime("Tabs closed", "\(stats.tabsClosed)")
                lifetime("Reflections kept", "\(journal.favourites.count)")
                Spacer()
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 12)
        }
        .onAppear(perform: countClutter)
        .onReceive(monitor.$snapshot) { _ in countClutter() }
    }

    /// Desktop and Downloads are only read once a sweep has begun, so macOS asks for folder access then.
    private func countClutter() {
        guard sweep.store.homesChosen || !sweep.store.runs.isEmpty else { return }
        desktopItems = SweepScanner.desktopCount()
        downloadsItems = (try? FileManager.default.contentsOfDirectory(atPath: SweepFiles.downloads.path).filter { !$0.hasPrefix(".") }.count) ?? 0
    }

    private var confirmTitle: String {
        let per = engine.staleTabCounts.map { "\($0.1) in \($0.0.name)" }.joined(separator: ", ")
        return "Close \(staleCount) stale tab\(staleCount == 1 ? "" : "s")? \(per)"
    }

    private var tabsDetail: String {
        if tabs.connected.isEmpty { return "Set up tab cleanup in Rules" }
        let per = tabs.connected.map { "\(tabs.snapshots[$0]?.tabs.count ?? 0) in \($0.name)" }.joined(separator: ", ")
        return "\(per), \(tabs.totalWindows) windows"
    }

    private var staleCount: Int {
        tabs.connected.reduce(0) { $0 + tabs.staleTabs($1).count }
    }

    private var protectedRunning: Int {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .filter { keepList.protecting(name: $0.localizedName ?? "", bundleID: $0.bundleIdentifier) != nil }
            .count
    }

    private func lifetime(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label + ":").font(Typeface.body(13)).foregroundStyle(Paper.stone)
            Text(value).font(Typeface.mono(13)).foregroundStyle(Paper.ink)
        }
    }
}

/// Memory used since midnight, with each breath marked.
struct MemoryTimelineView: View {
    var totalGB: Double
    @EnvironmentObject private var history: MemoryHistory

    var body: some View {
        let samples = history.todaySamples
        let breaths = history.todayBreaths
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Memory today").font(Typeface.heading(19)).tracking(-0.2)
                Spacer()
                if let first = samples.first {
                    Text("\(first.date.formatted(date: .omitted, time: .shortened)) to now")
                        .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                }
            }
            if samples.count < 3 {
                Text("The timeline fills in as the day goes on, one reading a minute.")
                    .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            } else {
                Chart {
                    ForEach(samples) { sample in
                        LineMark(x: .value("Time", sample.date), y: .value("GB used", sample.usedGB))
                            .foregroundStyle(Paper.ink)
                            .lineStyle(StrokeStyle(lineWidth: 1.6))
                            .interpolationMethod(.monotone)
                    }
                    ForEach(breaths) { mark in
                        RuleMark(x: .value("Breath", mark.date))
                            .foregroundStyle(Paper.moss)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Breath, \(String(format: "%.1f", mark.freedGB)) GB freed")
                                    .font(Typeface.body(11))
                                    .foregroundStyle(Paper.moss)
                            }
                    }
                }
                .chartYScale(domain: 0...max(1, totalGB))
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, totalGB / 2, totalGB]) { value in
                        AxisGridLine().foregroundStyle(Paper.line)
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text("\(Int(v.rounded()))").font(Typeface.mono(11)).foregroundStyle(Paper.stone)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 3)) { _ in
                        AxisValueLabel(format: .dateTime.hour())
                            .font(Typeface.mono(11))
                            .foregroundStyle(Paper.stone)
                    }
                }
                .frame(height: 140)
                .accessibilityLabel("Memory used today, in gigabytes, with breaths marked")
            }
        }
    }
}

/// Apps that have grown by 1 GB or more today.
struct GrowingAppsView: View {
    @EnvironmentObject private var growth: GrowthWatcher

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Growing through the day").font(Typeface.heading(19)).tracking(-0.2)
            if growth.growing.isEmpty {
                Text("No app has grown by 1 GB or more today.")
                    .font(Typeface.body(13)).foregroundStyle(Paper.stone)
            } else {
                VStack(spacing: 0) {
                    Hairrule()
                    ForEach(growth.growing) { app in
                        HStack(spacing: 10) {
                            StatusMark(kind: .needsYou)
                            Text(app.name).font(Typeface.body(14))
                            Spacer()
                            Text("+\(Fmt.gbLabel(app.growth)) since \(app.since.formatted(date: .omitted, time: .shortened))")
                                .font(Typeface.mono(13))
                        }
                        .padding(.vertical, 7)
                        Hairrule()
                    }
                }
            }
        }
    }
}

struct PreparingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView().controlSize(.small)
            Text("Measuring each app's memory").font(Typeface.body(14)).foregroundStyle(Paper.stone)
        }
    }
}
