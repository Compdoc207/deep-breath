import Foundation

final class BreathSettings: ObservableObject {
    private let d = UserDefaults.standard

    /// How long an app must go without being in front before a breath suggests quitting it.
    @Published var idleMinutes: Int { didSet { d.set(idleMinutes, forKey: "idleMinutes") } }
    /// Practice run: the whole breath runs and reports, but nothing is quit.
    @Published var practiceRun: Bool { didSet { d.set(practiceRun, forKey: "practiceRun") } }
    @Published var chimes: Bool { didSet { d.set(chimes, forKey: "chimes") } }
    /// A Stoic reflection on screen while the Mac recovers.
    @Published var reflections: Bool { didSet { d.set(reflections, forKey: "reflections") } }

    static let idleChoices = [15, 30, 60, 120, 240, 480]

    init() {
        let store = UserDefaults.standard
        idleMinutes = store.object(forKey: "idleMinutes") as? Int ?? 240
        practiceRun = store.object(forKey: "practiceRun") as? Bool ?? true
        chimes = store.object(forKey: "chimes") as? Bool ?? true
        reflections = store.object(forKey: "reflections") as? Bool ?? true
    }
}

/// Lifetime totals shown in the strip at the bottom of Home. Practice runs do not count.
final class LifetimeStats: ObservableObject {
    private let d = UserDefaults.standard
    @Published private(set) var breaths: Int
    @Published private(set) var reclaimedBytes: UInt64
    @Published private(set) var appsQuit: Int

    init() {
        let store = UserDefaults.standard
        breaths = store.integer(forKey: "life.breaths")
        reclaimedBytes = UInt64(max(0, store.double(forKey: "life.reclaimed")))
        appsQuit = store.integer(forKey: "life.appsQuit")
    }

    func record(reclaimed: UInt64, appsQuit quit: Int) {
        breaths += 1
        reclaimedBytes += reclaimed
        appsQuit += quit
        d.set(breaths, forKey: "life.breaths")
        d.set(Double(reclaimedBytes), forKey: "life.reclaimed")
        d.set(appsQuit, forKey: "life.appsQuit")
    }
}
