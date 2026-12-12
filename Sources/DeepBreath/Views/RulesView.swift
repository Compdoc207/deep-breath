import SwiftUI

struct RulesView: View {
    @EnvironmentObject private var keepList: KeepList
    @EnvironmentObject private var settings: BreathSettings
    @EnvironmentObject private var tabs: BrowserTabs
    @EnvironmentObject private var sweepStore: SweepStore
    @State private var undoneMessage: String?
    @State private var setupMessage: String?
    @State private var setupShown: Browser?
    @State private var newSite = ""
    @Environment(\.dismiss) private var dismiss
    @State private var newTerm = ""
    @State private var loginOn = LoginItem.isOn
    @State private var loginMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Rules").font(Typeface.heading(26)).tracking(-0.5)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(PaperButtonStyle(primary: true, compact: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            Hairrule()

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Breath").font(Typeface.heading(19))
                        settingRow(isOn: $settings.practiceRun,
                                   title: "Practice run",
                                   note: "Goes through the whole breath and shows the results, but quits nothing.")
                        settingRow(isOn: $settings.chimes,
                                   title: "Chimes",
                                   note: "One chime when a run starts, two notes when it finishes, a low tone when something needs you.")
                        settingRow(isOn: $settings.guidedBreath,
                                   title: "Guided breath",
                                   note: "Three rounds of breathe in 4, hold 4, breathe out 6 while the Mac recovers, about 42 seconds. Skip any time.")
                        settingRow(isOn: $settings.breathTones,
                                   title: "Breath tones",
                                   note: "A very soft tone counts each second, and a slightly higher one marks each change: breathe in, hold, breathe out. So you can close your eyes. Follows Chimes.")
                        settingRow(isOn: $settings.reflections,
                                   title: "Stoic reflection",
                                   note: "A different line from Marcus Aurelius, Seneca or Epictetus on each breath, to steady yourself while the Mac recovers.")
                        HStack(spacing: 10) {
                            Text("Idle after").font(Typeface.body(14))
                            Picker("", selection: $settings.idleMinutes) {
                                ForEach(BreathSettings.idleChoices, id: \.self) { m in
                                    Text(Fmt.idleLabel(minutes: m)).tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 140)
                            Text("without being in front").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Browser tabs").font(Typeface.heading(19))
                        Text("A small companion extension tells Deep Breath when each tab was last looked at. Nothing leaves this Mac.")
                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 0) {
                            ForEach(Browser.allCases.filter(\.isInstalledOnMac)) { b in
                                HStack(spacing: 10) {
                                    Text(b.name).font(Typeface.body(14, weight: .semibold))
                                    if tabs.isConnected(b) {
                                        StatusMark(kind: .done)
                                        Text("Connected, \(tabs.snapshots[b]?.tabs.count ?? 0) tabs").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                    } else {
                                        Text(BrowserSetup.isSetUp(b) ? "Waiting for the extension" : "Not set up")
                                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                    }
                                    Spacer()
                                    Button(BrowserSetup.isSetUp(b) ? "Set up again" : "Set up") {
                                        setupMessage = BrowserSetup.setUp(b)
                                        setupShown = b
                                    }
                                    .buttonStyle(PaperButtonStyle(compact: true))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                Hairrule()
                            }
                        }
                        .hairlinePanel()
                        if let b = setupShown {
                            if let setupMessage {
                                Text(setupMessage).font(Typeface.body(13)).foregroundStyle(Paper.terra)
                            } else {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Finish in \(b.name), on the extensions page that just opened:").font(Typeface.body(13, weight: .semibold))
                                    Text("1. Turn on Developer mode.").font(Typeface.body(13))
                                    Text("2. Click Load unpacked, and choose the Browser Extension folder Finder just showed.").font(Typeface.body(13))
                                    Text("3. Do this once in each \(b.name) profile you use. The status here turns to Connected within a minute.").font(Typeface.body(13))
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        HStack(spacing: 10) {
                            Text("Close tabs not looked at for").font(Typeface.body(14))
                            Picker("", selection: $tabs.staleHours) {
                                ForEach(BrowserTabs.staleChoices, id: \.self) { h in Text("\(h) hours").tag(h) }
                            }
                            .labelsHidden().frame(width: 110)
                        }
                        Text("Tabs on these sites never close").font(Typeface.body(14))
                        WrapList(items: tabs.keepSites) { site in
                            tabs.keepSites.removeAll { $0 == site }
                        }
                        HStack(spacing: 8) {
                            TextField("Site, such as claude.ai", text: $newSite)
                                .textFieldStyle(.plain).font(Typeface.body(14))
                                .padding(.horizontal, 10).frame(height: 30)
                                .background(Paper.linen)
                                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Paper.line, lineWidth: 1))
                                .onSubmit(addSite)
                            Button("Add", action: addSite).buttonStyle(PaperButtonStyle(compact: true))
                                .disabled(newSite.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Desktop sweep").font(Typeface.heading(19))
                        VStack(spacing: 0) {
                            ForEach(Array(sweepStore.businesses.enumerated()), id: \.offset) { i, b in
                                HStack(spacing: 10) {
                                    Text(b.name).font(Typeface.body(14, weight: .semibold))
                                    Text(b.home.map { $0.replacingOccurrences(of: SweepFiles.home.path, with: "~") } ?? "No home yet")
                                        .font(Typeface.mono(12)).foregroundStyle(Paper.stone).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    if b.home != nil {
                                        Button("Choose again") { sweepStore.businesses[i].home = nil }
                                            .buttonStyle(PaperButtonStyle(compact: true))
                                    }
                                }
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                Hairrule()
                            }
                        }
                        .hairlinePanel()
                        Text(sweepStore.learned
                             ? "The learning run is done, so sweeps file what your rules cover and ask about the rest."
                             : "Your first sweep is a learning run: you decide each item, and it learns from you.")
                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            .fixedSize(horizontal: false, vertical: true)
                        if !sweepStore.rules.isEmpty {
                            Text("Rules you taught it").font(Typeface.body(14, weight: .semibold))
                            VStack(spacing: 0) {
                                ForEach(sweepStore.rules) { rule in
                                    HStack(spacing: 10) {
                                        Text(ruleLabel(rule)).font(Typeface.body(13))
                                        Spacer()
                                        Button("Remove") { sweepStore.removeRule(rule) }.buttonStyle(PaperButtonStyle(compact: true))
                                    }
                                    .padding(.horizontal, 14).padding(.vertical, 6)
                                    Hairrule()
                                }
                            }
                            .hairlinePanel()
                        }
                        if !sweepStore.runs.isEmpty {
                            Text("History").font(Typeface.body(14, weight: .semibold))
                            VStack(spacing: 0) {
                                ForEach(sweepStore.runs.prefix(8)) { run in
                                    HStack(spacing: 10) {
                                        Text(run.date.formatted(date: .abbreviated, time: .shortened)).font(Typeface.mono(12))
                                        Text("\(run.moves.count) move\(run.moves.count == 1 ? "" : "s")").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                        Spacer()
                                        if run.undone {
                                            Text("Undone").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                        } else if !run.moves.isEmpty {
                                            Button("Undo") {
                                                let n = sweepStore.undo(run.id)
                                                undoneMessage = "\(n) item\(n == 1 ? "" : "s") went back where they were."
                                            }
                                            .buttonStyle(PaperButtonStyle(compact: true))
                                        }
                                    }
                                    .padding(.horizontal, 14).padding(.vertical, 6)
                                    Hairrule()
                                }
                            }
                            .hairlinePanel()
                            if let undoneMessage {
                                Text(undoneMessage).font(Typeface.body(13))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Start and shortcut").font(Typeface.heading(19))
                        settingRow(isOn: $loginOn,
                                   title: "Open at login",
                                   note: "Start Deep Breath with the Mac. Works best once the app is in your Applications folder.")
                        if let loginMessage {
                            Text(loginMessage).font(Typeface.body(13)).foregroundStyle(Paper.terra)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        settingRow(isOn: $settings.shortcut,
                                   title: "Breath shortcut: \(HotKey.label)",
                                   note: "Starts a breath from any app.")
                        settingRow(isOn: $settings.liveDockIcon,
                                   title: "Live Dock icon",
                                   note: "The Dock icon's ring shows the clean score, red to green.")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Gentle reminders").font(Typeface.heading(19))
                        settingRow(isOn: $settings.reminders,
                                   title: "Remind me when the Mac needs a breath",
                                   note: "A small pop-up from the menu bar with one low tone. Never while screen sharing or full screen.")
                        HStack(spacing: 10) {
                            Text("When pressure is elevated for").font(Typeface.body(14))
                            Picker("", selection: $settings.reminderAfterMinutes) {
                                ForEach(BreathSettings.reminderMinuteChoices, id: \.self) { m in Text("\(m) minutes").tag(m) }
                            }
                            .labelsHidden().frame(width: 130)
                            Text("or critical at any time").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                        .disabled(!settings.reminders)
                        HStack(spacing: 10) {
                            Text("At least").font(Typeface.body(14))
                            Picker("", selection: $settings.reminderSpacingHours) {
                                ForEach(BreathSettings.reminderSpacingChoices, id: \.self) { h in Text("\(h) hour\(h == 1 ? "" : "s")").tag(h) }
                            }
                            .labelsHidden().frame(width: 110)
                            Text("between reminders").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                        .disabled(!settings.reminders)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Never close").font(Typeface.heading(19))
                        Text("App names match as whole words, so ChatGPT covers every ChatGPT app. Entries with a dot, such as com.jetbrains., match bundle IDs.")
                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 0) {
                            ForEach(keepList.entries) { entry in
                                HStack(spacing: 10) {
                                    Text(entry.term).font(Typeface.body(14, weight: .semibold))
                                    Text(entry.note).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                    Spacer()
                                    Button("Remove") { keepList.remove(entry) }
                                        .buttonStyle(PaperButtonStyle(compact: true))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                if entry.id != keepList.entries.last?.id { Hairrule() }
                            }
                        }
                        .hairlinePanel()
                        HStack(spacing: 8) {
                            TextField("App name or bundle ID", text: $newTerm)
                                .textFieldStyle(.plain)
                                .font(Typeface.body(14))
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .background(Paper.linen)
                                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Paper.line, lineWidth: 1))
                                .onSubmit(add)
                            Button("Add", action: add)
                                .buttonStyle(PaperButtonStyle(compact: true))
                                .disabled(newTerm.trimmingCharacters(in: .whitespaces).isEmpty)
                            Spacer()
                            Button("Reset to defaults") { keepList.resetToDefaults() }
                                .buttonStyle(PaperButtonStyle(compact: true))
                        }
                    }
                }
                .padding(28)
            }
        }
        .frame(width: 660, height: 780)
        .onChange(of: loginOn) { _, on in
            loginMessage = LoginItem.set(on)
        }
        .background(Paper.bg)
        .preferredColorScheme(.light)
    }

    private func ruleLabel(_ rule: SweepRule) -> String {
        let what: String
        if rule.token.hasPrefix("word:") {
            what = "Named with \u{201C}\(rule.token.dropFirst(5))\u{201D}"
        } else {
            let parts = rule.token.dropFirst(5).split(separator: "|")
            what = (parts.first.map { $0.uppercased() } ?? "") + " files" + (parts.count > 1 ? " " + parts[1].replacingOccurrences(of: "from:", with: "from ") : "")
        }
        let whereTo: String
        switch rule.choice {
        case .business(let i): whereTo = sweepStore.businesses.indices.contains(i) ? sweepStore.businesses[i].name : "a home"
        case .archive: whereTo = "Archive"
        case .trash: whereTo = "the Trash"
        case .leave: whereTo = "stay on the Desktop"
        }
        return "\(what) → \(whereTo)" + (rule.subfolder.map { " > \($0)" } ?? "")
    }

    private func addSite() {
        var s = newSite.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let host = URL(string: s)?.host { s = host }
        if !s.isEmpty && !tabs.keepSites.contains(s) { tabs.keepSites.append(s) }
        newSite = ""
    }

    private func add() {
        keepList.add(newTerm)
        newTerm = ""
    }

    private func settingRow(isOn: Binding<Bool>, title: String, note: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            PaperCheckbox(isOn: isOn).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typeface.body(14, weight: .semibold))
                Text(note).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Small hairline chips with a remove button, wrapping across lines.
struct WrapList: View {
    var items: [String]
    var onRemove: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 6) {
                    Text(item).font(Typeface.body(13))
                    Button { onRemove(item) } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(Paper.stone)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(item)")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Paper.linen)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Paper.line, lineWidth: 1))
            }
        }
    }
}

/// Lays children out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
