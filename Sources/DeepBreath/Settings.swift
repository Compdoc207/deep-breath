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
    /// Three rounds of breathe in 4, hold 4, breathe out 6, alongside the clean.
    @Published var guidedBreath: Bool { didSet { d.set(guidedBreath, forKey: "guidedBreath") } }
    /// Soft tones at each change of the guided breath, so eyes can close.
    @Published var breathTones: Bool { didSet { d.set(breathTones, forKey: "breathTones") } }
    @Published var liveDockIcon: Bool { didSet { d.set(liveDockIcon, forKey: "liveDockIcon") } }
    @Published var shortcut: Bool { didSet { d.set(shortcut, forKey: "shortcut") } }
    @Published var reminders: Bool { didSet { d.set(reminders, forKey: "reminders") } }
    @Published var reminderAfterMinutes: Int { didSet { d.set(reminderAfterMinutes, forKey: "reminderAfterMinutes") } }
    @Published var reminderSpacingHours: Int { didSet { d.set(reminderSpacingHours, forKey: "reminderSpacingHours") } }

    static let reminderMinuteChoices = [5, 10, 20, 30]
    static let reminderSpacingChoices = [1, 2, 4]

    static let idleChoices = [15, 30, 60, 120, 240, 480]

    init() {
        let store = UserDefaults.standard
        idleMinutes = store.object(forKey: "idleMinutes") as? Int ?? 240
        // Live by default: Kev asked to move from practice to real runs. Switch any saved
        // practice setting off once; after that, the Rules and Home switches decide.
        if !store.bool(forKey: "practiceRun.wentLive.v1") {
            store.set(false, forKey: "practiceRun")
            store.set(true, forKey: "practiceRun.wentLive.v1")
        }
        practiceRun = store.object(forKey: "practiceRun") as? Bool ?? false
        chimes = store.object(forKey: "chimes") as? Bool ?? true
        reflections = store.object(forKey: "reflections") as? Bool ?? true
        guidedBreath = store.object(forKey: "guidedBreath") as? Bool ?? true
        breathTones = store.object(forKey: "breathTones") as? Bool ?? true
        liveDockIcon = store.object(forKey: "liveDockIcon") as? Bool ?? true
        shortcut = store.object(forKey: "shortcut") as? Bool ?? true
        reminders = store.object(forKey: "reminders") as? Bool ?? true
        reminderAfterMinutes = store.object(forKey: "reminderAfterMinutes") as? Int ?? 10
        reminderSpacingHours = store.object(forKey: "reminderSpacingHours") as? Int ?? 2
    }
}

/// Lifetime totals shown in the strip at the bottom of Home. Practice runs do not count.
final class LifetimeStats: ObservableObject {
    private let d = UserDefaults.standard
    @Published private(set) var breaths: Int
    @Published private(set) var reclaimedBytes: UInt64
    @Published private(set) var appsQuit: Int
    @Published private(set) var tabsClosed: Int

    init() {
        let store = UserDefaults.standard
        breaths = store.integer(forKey: "life.breaths")
        reclaimedBytes = UInt64(max(0, store.double(forKey: "life.reclaimed")))
        appsQuit = store.integer(forKey: "life.appsQuit")
        tabsClosed = store.integer(forKey: "life.tabsClosed")
    }

    func addTabsClosed(_ n: Int) {
        tabsClosed += n
        d.set(tabsClosed, forKey: "life.tabsClosed")
    }

    func record(reclaimed: UInt64, appsQuit quit: Int, tabsClosed tabs: Int = 0) {
        tabsClosed += tabs
        d.set(tabsClosed, forKey: "life.tabsClosed")
        breaths += 1
        reclaimedBytes += reclaimed
        appsQuit += quit
        d.set(breaths, forKey: "life.breaths")
        d.set(Double(reclaimedBytes), forKey: "life.reclaimed")
        d.set(appsQuit, forKey: "life.appsQuit")
    }
}
