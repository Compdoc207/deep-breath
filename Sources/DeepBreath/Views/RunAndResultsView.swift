import SwiftUI

/// Exhale: the breathing ring and the falling gauge, each item ticking off as it closes.
struct RunningView: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var monitor: MemoryMonitor

    var body: some View {
        let s = monitor.snapshot
        HStack(alignment: .center, spacing: 40) {
            let liveUsed = engine.liveUsed ?? s.used
            GaugeView(used: liveUsed, total: s.total,
                      score: CleanScore.memory(s, used: liveUsed), breathing: true)
                .frame(width: 250, height: 340)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 14) {
                Text("Exhale").font(Typeface.heading(30)).tracking(-0.6)
                Text(subtitle).font(Typeface.body(14)).foregroundStyle(Paper.stone)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if engine.runItems.isEmpty {
                            Text("Nothing ticked. Measuring memory again.").font(Typeface.body(14))
                        }
                        ForEach(engine.runItems) { item in
                            HStack(spacing: 8) {
                                StatusMark(kind: mark(item.state))
                                Text(label(item)).font(Typeface.body(14))
                                Spacer()
                                Text(Fmt.gbLabel(item.footprint)).font(Typeface.mono(13)).foregroundStyle(Paper.stone)
                            }
                        }
                    }
                }
                .frame(maxHeight: 260)
                if let r = engine.reflection {
                    Hairrule().padding(.top, 6)
                    ReflectionView(reflection: r)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(32)
    }

    private var subtitle: String {
        if case let .settling(n) = engine.stage {
            return "Letting memory settle: \(n) s. Breathe with the logo, in as it fades and out as it returns."
        }
        return engine.settings.practiceRun ? "Practice run: going through the list without quitting." : "Asking each app to quit, the same as Command-Q."
    }

    private func mark(_ s: RunItem.State) -> StatusMark.Kind {
        switch s {
        case .pending: return .pending
        case .quitting: return .working
        case .quit: return .done
        case .practice: return .soft
        case .waiting: return .needsYou
        }
    }

    private func label(_ item: RunItem) -> String {
        switch item.state {
        case .pending: return item.name
        case .quitting: return "Quitting \(item.name)"
        case .quit: return "Quit \(item.name)"
        case .practice: return "Would quit \(item.name)"
        case .waiting: return "\(item.name) is waiting on you"
        }
    }
}

/// Results: before and after cards, then "What I did".
struct ResultsView: View {
    @EnvironmentObject private var engine: BreathEngine

    var body: some View {
        if let r = engine.result {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(r.practice ? "Practice run done" : "Breathed out")
                                .font(Typeface.heading(30)).tracking(-0.6)
                            Text(headline(r)).font(Typeface.body(15)).foregroundStyle(Paper.stone)
                        }

                        HStack(spacing: 0) {
                            BeforeAfter(label: "Memory used",
                                        before: "\(Fmt.gb(r.before.used)) GB",
                                        after: "\(Fmt.gb(r.after.used)) GB",
                                        change: delta(r.before.used, r.after.used, unit: "freed"))
                            BeforeAfter(label: "Memory pressure",
                                        before: r.before.pressure.label,
                                        after: r.after.pressure.label,
                                        change: r.after.pressure < r.before.pressure ? "eased" : (r.after.pressure == r.before.pressure ? "unchanged" : "rose"),
                                        good: r.after.pressure < r.before.pressure)
                            BeforeAfter(label: "Swap in use",
                                        before: Fmt.gbLabel(r.before.swap),
                                        after: Fmt.gbLabel(r.after.swap),
                                        change: delta(r.before.swap, r.after.swap, unit: "down"))
                            BeforeAfter(label: "Running apps",
                                        before: "\(r.before.runningApps)",
                                        after: "\(r.after.runningApps)",
                                        change: r.after.runningApps < r.before.runningApps ? "down \(r.before.runningApps - r.after.runningApps)" : "unchanged",
                                        good: r.after.runningApps < r.before.runningApps)
                        }
                        .overlay(Rectangle().stroke(Paper.line, lineWidth: 0.5))
                        .background(Paper.linen)

                        if let reflection = engine.reflection {
                            ReflectionView(reflection: reflection, label: "To carry with you")
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("What I did").font(Typeface.heading(19)).tracking(-0.2)
                            ForEach(Array(r.whatIDid.enumerated()), id: \.offset) { _, line in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    StatusMark(kind: line.needsYou ? .needsYou : .done)
                                    Text(line.text).font(Typeface.body(14))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Hairrule()
                HStack {
                    Button("Done") { engine.done() }
                        .buttonStyle(PaperButtonStyle(primary: true))
                        .keyboardShortcut(.defaultAction)
                    Spacer()
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 18)
            }
        }
    }

    private func headline(_ r: BreathResult) -> String {
        if r.practice { return "This is what a real breath would have done." }
        if r.freed > 0 { return "Freed \(Fmt.gbLabel(r.freed)) of memory." }
        return "Memory measured again."
    }

    private func delta(_ before: UInt64, _ after: UInt64, unit: String) -> String {
        guard before > after else { return "unchanged" }
        let d = before - after
        return d < 50_000_000 ? "unchanged" : "\(Fmt.gbLabel(d)) \(unit)"
    }
}

struct BeforeAfter: View {
    var label: String
    var before: String
    var after: String
    var change: String
    var good: Bool? = nil

    var body: some View {
        let isGood = good ?? (change != "unchanged")
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Typeface.body(13)).foregroundStyle(Paper.stone)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(before).font(Typeface.mono(15, weight: .regular)).foregroundStyle(Paper.stone)
                Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(Paper.stone)
                Text(after).font(Typeface.mono(20)).foregroundStyle(Paper.ink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text(change)
                .font(Typeface.body(13, weight: isGood ? .semibold : .regular))
                .foregroundStyle(isGood ? Paper.moss : Paper.stone)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .overlay(Rectangle().stroke(Paper.line, lineWidth: 0.5))
    }
}

/// A Stoic reflection set like a line in a print journal: Newsreader for the words, stone for the source.
struct ReflectionView: View {
    var reflection: Reflection
    var label: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label).font(Typeface.body(13)).foregroundStyle(Paper.stone)
            }
            Text(reflection.text)
                .font(Typeface.heading(20))
                .tracking(-0.2)
                .lineSpacing(3)
                .foregroundStyle(Paper.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(reflection.author), \(reflection.source)")
                .font(Typeface.body(13))
                .foregroundStyle(Paper.stone)
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) {
            Rectangle().fill(Paper.line).frame(width: 2)
        }
        .frame(maxWidth: 560, alignment: .leading)
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }
}
