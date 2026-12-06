import AppKit
import SwiftUI
import CoreGraphics

/// Times when a pop-up would interrupt: someone is screen sharing, or the front app is full screen.
/// (macOS gives apps no public way to read whether a Focus is on, so Focus is not checked.)
enum Quiet {
    static func now() -> Bool { screenSharing() || frontAppFullScreen() }

    static func screenSharing() -> Bool {
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.apple.ScreenSharing" }) {
            return true
        }
        // Someone sharing this Mac's screen runs the screensharingd service.
        let capacity = Int(proc_listallpids(nil, 0)) + 128
        var pids = [pid_t](repeating: 0, count: max(capacity, 256))
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        for pid in pids.prefix(max(0, n)) where pid > 0 {
            if let path = FootprintReader.path(pid: pid), path.hasSuffix("/screensharingd") { return true }
        }
        return false
    }

    static func frontAppFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let screens = NSScreen.screens.map { $0.frame.size }
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? Int32) == front.processIdentifier,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { continue }
            if screens.contains(where: { abs($0.width - bounds.width) < 2 && abs($0.height - bounds.height) < 2 }) {
                return true
            }
        }
        return false
    }
}

/// Watches memory pressure and drops a small pop-up from the menu bar when the Mac needs a breath:
/// pressure elevated for the set time, or critical. One at a time, at least the set hours apart
/// (critical waits only 15 minutes), never while screen sharing or full screen.
@MainActor
final class ReminderCenter {
    private let monitor: MemoryMonitor
    private let settings: BreathSettings
    private let journal: Journal
    private let engine: BreathEngine
    private let tabs: BrowserTabs
    private var elevatedSince: Date?
    private var timer: Timer?
    private var panel: NSPanel?
    private let d = UserDefaults.standard

    init(monitor: MemoryMonitor, settings: BreathSettings, journal: Journal, engine: BreathEngine, tabs: BrowserTabs) {
        self.tabs = tabs
        self.monitor = monitor
        self.settings = settings
        self.journal = journal
        self.engine = engine
    }

    func start() {
        // The timer fires on the main run loop, so this is already on the main actor.
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    private func date(_ key: String) -> Date? {
        (d.object(forKey: key) as? Double).map { Date(timeIntervalSince1970: $0) }
    }
    private func setDate(_ key: String, _ date: Date) { d.set(date.timeIntervalSince1970, forKey: key) }

    func check() {
        let s = monitor.snapshot
        let now = Date()
        if s.pressure >= .elevated {
            if elevatedSince == nil { elevatedSince = now }
        } else {
            elevatedSince = nil
        }
        guard settings.reminders, panel == nil, !engine.isBusy, engine.stage == .home else { return }
        let critical = s.pressure == .critical
        let minutes = elevatedSince.map { Int(now.timeIntervalSince($0) / 60) } ?? 0
        let pressureTrip = critical || (elevatedSince != nil && minutes >= settings.reminderAfterMinutes)
        // Too many tabs or windows also trips it: more than 150 tabs or 15 windows.
        let tabTrip = tabs.totalTabs > 150 || tabs.totalWindows > 15
        guard pressureTrip || tabTrip else { return }
        if let until = date("reminder.silencedUntil"), now < until { return }
        if let until = date("reminder.snoozedUntil"), now < until { return }
        if let last = date("reminder.lastShown") {
            let gap = critical ? 15 * 60 : Double(settings.reminderSpacingHours) * 3600
            if now.timeIntervalSince(last) < gap { return }
        }
        guard !Quiet.now() else { return }

        var why: String
        if critical {
            why = "Memory pressure is critical, with \(Fmt.gbLabel(s.swap)) of swap in use."
        } else if pressureTrip {
            why = "Memory pressure has been elevated for \(minutes) minutes, with \(Fmt.gbLabel(s.swap)) of swap in use."
        } else {
            why = "Memory is fine, but clutter is building."
        }
        if tabTrip {
            why += " \(tabs.totalTabs) tabs are open in \(tabs.totalWindows) windows."
        }
        show(why: why, score: CleanScore.memory(s))
    }

    private func show(why: String, score: Double) {
        setDate("reminder.lastShown", Date())
        let reflection = settings.reflections ? Reflections.next(journal: journal) : nil
        let view = ReminderView(why: why, score: score, reflection: reflection,
                                onBreathe: { [weak self] in
                                    self?.close()
                                    NotificationCenter.default.post(name: .deepBreathStart, object: nil)
                                },
                                onLater: { [weak self] in
                                    self?.setDate("reminder.snoozedUntil", Date().addingTimeInterval(3600))
                                    self?.close()
                                },
                                onNotToday: { [weak self] in
                                    let cal = Calendar.current
                                    let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
                                    let morning = cal.date(bySettingHour: 7, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                                    self?.setDate("reminder.silencedUntil", morning)
                                    self?.close()
                                })
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.nonactivatingPanel, .borderless],
                        backing: .buffered, defer: false)
        p.contentView = host
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        if let screen = NSScreen.main {
            let v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: v.maxX - size.width - 16, y: v.maxY - size.height - 8))
        }
        p.orderFrontRegardless()
        panel = p
        Chimes.shared.enabled = settings.chimes
        Chimes.shared.needsYou()
    }

    private func close() {
        panel?.orderOut(nil)
        panel = nil
    }
}

struct ReminderView: View {
    var why: String
    var score: Double
    var reflection: Reflection?
    var onBreathe: () -> Void
    var onLater: () -> Void
    var onNotToday: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                LogoMark(fraction: score / 100, ringColour: TreeColour.color(score), treeColour: TreeColour.color(score))
                    .frame(width: 26, height: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Time for a deep breath").font(Typeface.heading(19))
                    Text(why).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        .fixedSize(horizontal: false, vertical: true)
                    if let r = reflection {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.text).font(Typeface.heading(15)).foregroundStyle(Paper.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(r.author), \(r.source)").font(Typeface.body(12)).foregroundStyle(Paper.stone)
                        }
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) { Rectangle().fill(Paper.line).frame(width: 2) }
                        .padding(.top, 6)
                    }
                }
            }
            HStack(spacing: 8) {
                Button("Take a Deep Breath", action: onBreathe).buttonStyle(PaperButtonStyle(primary: true, compact: true))
                Button("In an hour", action: onLater).buttonStyle(PaperButtonStyle(compact: true))
                Button("Not today", action: onNotToday).buttonStyle(PaperButtonStyle(compact: true))
            }
        }
        .padding(18)
        .frame(width: 380, alignment: .leading)
        .background(Paper.linen)
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Paper.lineStrong, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .foregroundStyle(Paper.ink)
        .preferredColorScheme(.light)
    }
}
