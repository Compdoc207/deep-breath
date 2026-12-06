import SwiftUI
import AppKit

struct MainView: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var monitor: MemoryMonitor
    @EnvironmentObject private var keepList: KeepList
    @EnvironmentObject private var settings: BreathSettings
    @State private var showRules = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairrule()
            Group {
                switch engine.stage {
                case .home: HomeView()
                case .preparing: PreparingView()
                case .preview: PreviewView()
                case .running, .settling: RunningView()
                case .results: ResultsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 860, minHeight: 640)
        .background(Paper.bg)
        .foregroundStyle(Paper.ink)
        .preferredColorScheme(.light)
        .tint(Paper.moss)
        .sheet(isPresented: $showRules) {
            RulesView().environmentObject(keepList).environmentObject(settings)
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
            Button("Rules") { showRules = true }
                .buttonStyle(PaperButtonStyle(compact: true))
                .disabled(engine.isBusy)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
    }

    private var stateText: String {
        switch engine.stage {
        case .home: return "Ready"
        case .preparing: return "Looking at what is open"
        case .preview: return "Inhale"
        case .running: return "Exhale"
        case .settling: return "Letting memory settle"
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

    var body: some View {
        let s = monitor.snapshot
        let score = CleanScore.memory(s)
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 32) {
                VStack(spacing: 22) {
                    GaugeView(used: s.used, total: s.total, score: score)
                        .frame(width: 250, height: 340)
                    PressureScaleView(pressure: s.pressure, since: monitor.pressureSince, swap: s.swap)
                        .frame(maxWidth: 300)
                }
                .frame(maxWidth: .infinity)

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
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 28)

            Spacer(minLength: 0)
            Hairrule().padding(.horizontal, 32)

            HStack(spacing: 14) {
                Button("Take a Deep Breath") { Task { await engine.inhale() } }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                Text(settings.practiceRun
                     ? "Practice run is on: you will see what would close, and nothing quits."
                     : "You will see the list first, and nothing quits until you press Exhale.")
                    .font(Typeface.body(13))
                    .foregroundStyle(Paper.stone)
                Spacer()
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 22)

            Hairrule()
            HStack(spacing: 28) {
                lifetime("Breaths", "\(stats.breaths)")
                lifetime("Reclaimed", Fmt.gbLabel(stats.reclaimedBytes))
                lifetime("Apps quit", "\(stats.appsQuit)")
                Spacer()
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 12)
        }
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

struct PreparingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView().controlSize(.small)
            Text("Measuring each app's memory").font(Typeface.body(14)).foregroundStyle(Paper.stone)
        }
    }
}
