import SwiftUI
import AppKit

/// The menu bar icon: a small ring showing memory used, in the clean-score colour.
struct MenuBarLabel: View {
    @ObservedObject var monitor: MemoryMonitor

    var body: some View {
        let s = monitor.snapshot
        let fraction = s.total > 0 ? Double(s.used) / Double(s.total) : 0
        Image(nsImage: RingIcon.image(fraction: fraction, colour: TreeColour.nsColor(CleanScore.memory(s))))
            .accessibilityLabel("Deep Breath, \(Fmt.gb(s.used)) GB used")
    }
}

enum RingIcon {
    static func image(fraction: Double, colour: NSColor) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let lineWidth: CGFloat = 2.6
            let inset = rect.insetBy(dx: 2, dy: 2)
            let track = NSBezierPath(ovalIn: inset)
            track.lineWidth = lineWidth
            NSColor.labelColor.withAlphaComponent(0.25).setStroke()
            track.stroke()

            let f = max(0.02, min(1, fraction))
            let arc = NSBezierPath()
            arc.appendArc(withCenter: NSPoint(x: rect.midX, y: rect.midY),
                          radius: inset.width / 2,
                          startAngle: 90,
                          endAngle: 90 - 360 * f,
                          clockwise: true)
            arc.lineWidth = lineWidth
            arc.lineCapStyle = .round
            colour.setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}

struct MenuBarView: View {
    @EnvironmentObject private var monitor: MemoryMonitor
    @EnvironmentObject private var engine: BreathEngine
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = monitor.snapshot
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                GaugeView(used: s.used, total: s.total, score: CleanScore.memory(s), ring: s.pressure.colour)
                    .frame(width: 92, height: 92)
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
                Button { showMain() } label: { Text("Open Deep Breath").frame(maxWidth: .infinity) }
                    .buttonStyle(PaperButtonStyle())
            }
            Hairrule()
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
