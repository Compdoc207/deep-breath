import SwiftUI
import AppKit

/// The menu bar icon: a small copy of the logo whose ring shows the clean score, red to green.
struct MenuBarLabel: View {
    @ObservedObject var monitor: MemoryMonitor
    let engine: BreathEngine
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = monitor.snapshot
        let score = CleanScore.memory(s)
        Image(nsImage: LogoIcon.image(fraction: score / 100, colour: TreeColour.nsColor(score)))
            .accessibilityLabel("Deep Breath, \(Fmt.gb(s.used)) GB used")
            // The shortcut and the reminder pop-up start a breath from here, as the menu bar is always present.
            .onReceive(NotificationCenter.default.publisher(for: .deepBreathStart)) { _ in
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                Task { await engine.inhale() }
            }
    }
}

enum LogoIcon {
    static func image(fraction: Double, colour: NSColor) -> NSImage {
        let size = NSSize(width: 17, height: 19)
        let tree = Logo.tree.map { Logo.tinted($0, colour) }
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(LogoGeometry.ring(in: rect, fraction: 1))
            ctx.setFillColor(NSColor.labelColor.withAlphaComponent(0.25).cgColor)
            ctx.fillPath()
            ctx.addPath(LogoGeometry.ring(in: rect, fraction: fraction))
            ctx.setFillColor(colour.cgColor)
            ctx.fillPath()
            tree?.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
        image.isTemplate = false
        return image
    }

}

struct MenuBarView: View {
    @EnvironmentObject private var monitor: MemoryMonitor
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var settings: BreathSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = monitor.snapshot
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                GaugeView(used: s.used, total: s.total, score: CleanScore.memory(s), showReadout: false)
                    .frame(width: 70, height: 80)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Deep Breath").font(Typeface.heading(19))
                    Text("\(Fmt.gb(s.used)) GB of \(Fmt.gb(s.total, digits: 0)) GB").font(Typeface.mono(14))
                    Text("Swap \(Fmt.gbLabel(s.swap))").font(Typeface.body(12)).foregroundStyle(Paper.stone)
                }
            }
            PressureScaleView(pressure: s.pressure, since: monitor.pressureSince, swap: s.swap, compact: true)
            VStack(spacing: 8) {
                Button {
                    showMain()
                    Task { await engine.inhale() }
                } label: { Text("Take a Deep Breath").frame(maxWidth: .infinity) }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .disabled(engine.isBusy)
                if !engine.staleTabCounts.isEmpty {
                    let n = engine.staleTabCounts.reduce(0) { $0 + $1.1 }
                    Button {
                        Task { await engine.closeStaleTabsNow() }
                    } label: { Text("Close \(n) stale tab\(n == 1 ? "" : "s")").frame(maxWidth: .infinity) }
                        .buttonStyle(PaperButtonStyle())
                        .disabled(engine.closingTabs || engine.isBusy)
                }
                if let msg = engine.tabMessage {
                    Text(msg).font(Typeface.body(12)).foregroundStyle(Paper.stone)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { showMain() } label: { Text("Open Deep Breath").frame(maxWidth: .infinity) }
                    .buttonStyle(PaperButtonStyle())
            }
            Hairrule()
            if settings.shortcut {
                HStack {
                    Text("Shortcut").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    Spacer()
                    Text(HotKey.label).font(Typeface.mono(13))
                }
            }
            Button("Quit Deep Breath") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(Typeface.body(13))
                .foregroundStyle(Paper.stone)
        }
        .padding(18)
        .frame(width: 300)
        .background(Paper.bg)
        .foregroundStyle(Paper.ink)
        .preferredColorScheme(.light)
    }

    private func showMain() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
