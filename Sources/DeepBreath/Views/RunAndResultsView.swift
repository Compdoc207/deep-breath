import SwiftUI

/// Exhale: the logo gauge climbing as apps close, each item ticking off, the guided breath
/// beside it and a Stoic reflection underneath.
struct RunningView: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var monitor: MemoryMonitor
    @EnvironmentObject private var settings: BreathSettings

    var body: some View {
        let s = monitor.snapshot
        let liveUsed = engine.liveUsed ?? s.used
        HStack(alignment: .center, spacing: 40) {
            VStack(spacing: 18) {
                if let start = engine.breathStart {
                    TimelineView(.animation) { context in
                        let state = BreathPattern.state(at: context.date.timeIntervalSince(start))
                        let done = state.finished || engine.breathSkipped
                        VStack(spacing: 18) {
                            GaugeView(used: liveUsed, total: s.total,
                                      score: CleanScore.memory(s, used: liveUsed),
                                      markOpacity: done ? 1 : BreathPattern.treeOpacity(state))
                                .frame(width: 230, height: 310)
                            if !engine.breathSkipped {
                                BreathPacerView(state: state, onSkip: { engine.skipBreath() })
                                    .frame(maxWidth: 330)
                            }
                        }
                        .onChange(of: cueKey(state)) { _, _ in
                            guard settings.breathTones && settings.chimes && !done else { return }
                            if state.secondInPhase == 0 {
                                Chimes.shared.breathChange()
                            } else {
                                Chimes.shared.breathCount()
                            }
                        }
                    }
                } else {
                    GaugeView(used: liveUsed, total: s.total,
                              score: CleanScore.memory(s, used: liveUsed), breathing: true)
                        .frame(width: 230, height: 310)
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 14) {
                Text("Exhale").font(Typeface.heading(30)).tracking(-0.6)
                Text(subtitle).font(Typeface.body(14)).foregroundStyle(Paper.stone)
                    .fixedSize(horizontal: false, vertical: true)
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
                                if !item.isTabs {
                                    Text(Fmt.gbLabel(item.footprint)).font(Typeface.mono(13)).foregroundStyle(Paper.stone)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 220)
                if let r = engine.reflection {
                    Hairrule().padding(.top, 6)
                    ReflectionView(reflection: r)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(32)
    }

    /// Changes once a second, so a soft tone counts and a higher one marks each change.
    private func cueKey(_ s: BreathPattern.State) -> Int {
        s.finished ? -1 : s.round * 1000 + s.phase.rawValue * 100 + s.secondInPhase
    }

    private var subtitle: String {
        switch engine.stage {
        case let .settling(n):
            return "Letting memory settle before measuring again: \(n) s."
        case .breathing:
            return "Memory has settled. Finishing the breath with you."
        default:
            return engine.settings.practiceRun ? "Practice run: going through the list without quitting." : "Asking each app to quit, the same as Command-Q."
        }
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
        if item.isTabs {
            switch item.state {
            case .pending: return "\(item.name): \(item.detail)"
            case .quitting: return "Closing stale tabs in \(item.name)"
            case .waiting: return "\(item.name) \(item.detail)"
            default: return "\(item.name): \(item.detail)"
            }
        }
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
                            if let tb = r.tabsBefore, let ta = r.tabsAfter {
                                BeforeAfter(label: "Browser tabs",
                                            before: "\(tb)",
                                            after: "\(ta)",
                                            change: ta < tb ? "down \(tb - ta)" : "unchanged",
                                            good: ta < tb)
                            }
                            BeforeAfter(label: "Running apps",
                                        before: "\(r.before.runningApps)",
                                        after: "\(r.after.runningApps)",
                                        change: r.after.runningApps < r.before.runningApps ? "down \(r.before.runningApps - r.after.runningApps)" : "unchanged",
                                        good: r.after.runningApps < r.before.runningApps)
                        }
                        .overlay(Rectangle().stroke(Paper.line, lineWidth: 0.5))
                        .background(Paper.linen)

                        if let reflection = engine.reflection {
                            CarryWithYou(reflection: reflection)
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

/// The reflection on the results, with a star to keep it and one line for the journal.
struct CarryWithYou: View {
    var reflection: Reflection
    @EnvironmentObject private var journal: Journal
    @State private var note = ""
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("To carry with you").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                Spacer()
                Button {
                    journal.toggleFavourite(reflection)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: journal.isFavourite(reflection) ? "star.fill" : "star")
                            .foregroundStyle(journal.isFavourite(reflection) ? Paper.ochre : Paper.ink)
                        Text(journal.isFavourite(reflection) ? "Kept" : "Keep this one")
                    }
                }
                .buttonStyle(PaperButtonStyle(compact: true))
                .accessibilityLabel(journal.isFavourite(reflection) ? "Remove from favourites" : "Keep this reflection as a favourite")
            }
            ReflectionView(reflection: reflection)
            if saved {
                HStack(spacing: 8) {
                    StatusMark(kind: .done)
                    Text("Saved to your journal.").font(Typeface.body(14))
                }
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("What will I set down today?").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        TextField("One line, kept on this Mac", text: $note)
                            .textFieldStyle(.plain)
                            .font(Typeface.body(15))
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(Paper.linen)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Paper.line, lineWidth: 1))
                            .onSubmit(save)
                    }
                    Button("Save to journal", action: save)
                        .buttonStyle(PaperButtonStyle())
                        .disabled(note.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .frame(maxWidth: 620)
            }
        }
        .padding(.top, 18)
        .overlay(alignment: .top) { Hairrule() }
    }

    private func save() {
        guard !note.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        journal.add(note: note, for: reflection)
        saved = true
    }
}
