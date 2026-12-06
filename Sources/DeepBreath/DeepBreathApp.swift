import SwiftUI
import AppKit

@main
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
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 940, height: 700)

        MenuBarExtra {
            MenuBarView()
                .environmentObject(model.monitor)
                .environmentObject(model.engine)
        } label: {
            MenuBarLabel(monitor: model.monitor)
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
    let engine: BreathEngine

    init() {
        let monitor = MemoryMonitor()
        let keepList = KeepList()
        let settings = BreathSettings()
        let stats = LifetimeStats()
        self.monitor = monitor
        self.keepList = keepList
        self.settings = settings
        self.stats = stats
        self.engine = BreathEngine(monitor: monitor, keepList: keepList, settings: settings, stats: stats)
        ActivityTracker.shared.start()
        Chimes.shared.enabled = settings.chimes
    }
}
