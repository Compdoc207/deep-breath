import SwiftUI
import AppKit
import Combine

/// Chrome and Edge start this same executable as the tab helper; otherwise it is the app.
@main
enum Entry {
    static func main() {
        if NativeHost.shouldRun(CommandLine.arguments) {
            NativeHost.run()
        }
        DeepBreathApp.main()
    }
}

struct DeepBreathApp: App {
    @StateObject private var model = AppModel()

    init() {
        Typeface.registerBundledFonts()
    }

    var body: some Scene {
        Window("Deep Breath", id: "main") {
            MainView()
                .environmentObject(model.monitor)
                .environmentObject(model.engine)
                .environmentObject(model.keepList)
                .environmentObject(model.settings)
                .environmentObject(model.stats)
                .environmentObject(model.history)
                .environmentObject(model.growth)
                .environmentObject(model.journal)
                .environmentObject(model.tabs)
                .environmentObject(model.sweepStore)
                .environmentObject(model.sweep)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1040, height: 820)

        MenuBarExtra {
            MenuBarView()
                .environmentObject(model.monitor)
                .environmentObject(model.engine)
                .environmentObject(model.settings)
        } label: {
            MenuBarLabel(monitor: model.monitor, engine: model.engine)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppModel: ObservableObject {
    let monitor: MemoryMonitor
    let keepList: KeepList
    let settings: BreathSettings
    let stats: LifetimeStats
    let history: MemoryHistory
    let growth: GrowthWatcher
    let journal: Journal
    let tabs: BrowserTabs
    let sweepStore: SweepStore
    let sweep: SweepEngine
    let engine: BreathEngine
    let reminders: ReminderCenter
    let dock = DockIconController()
    private var watchers: Set<AnyCancellable> = []

    init() {
        let monitor = MemoryMonitor()
        let keepList = KeepList()
        let settings = BreathSettings()
        let stats = LifetimeStats()
        let history = MemoryHistory()
        let journal = Journal()
        let tabs = BrowserTabs()
        let engine = BreathEngine(monitor: monitor, keepList: keepList, settings: settings, stats: stats,
                                  history: history, journal: journal, tabs: tabs)
        self.monitor = monitor
        self.keepList = keepList
        self.settings = settings
        self.stats = stats
        self.history = history
        self.growth = GrowthWatcher()
        self.journal = journal
        self.tabs = tabs
        let sweepStore = SweepStore()
        self.sweepStore = sweepStore
        self.sweep = SweepEngine(store: sweepStore, settings: settings, journal: journal)
        self.engine = engine
        self.reminders = ReminderCenter(monitor: monitor, settings: settings, journal: journal, engine: engine, tabs: tabs)
        BrowserSetup.refreshManifests()

        ActivityTracker.shared.start()
        Chimes.shared.enabled = settings.chimes
        reminders.start()

        // Live Dock icon: the ring follows the clean score, including during a breath.
        let dock = self.dock
        settings.$liveDockIcon
            .sink { on in dock.setEnabled(on) }
            .store(in: &watchers)
        monitor.$snapshot
            .combineLatest(engine.$liveUsed, settings.$liveDockIcon)
            .sink { snapshot, live, on in
                if on { dock.update(score: CleanScore.memory(snapshot, used: live)) }
            }
            .store(in: &watchers)

        // Control-Option-B from anywhere.
        settings.$shortcut
            .sink { on in on ? HotKey.shared.register() : HotKey.shared.unregister() }
            .store(in: &watchers)
        settings.$chimes
            .sink { on in Chimes.shared.enabled = on }
            .store(in: &watchers)
    }
}
