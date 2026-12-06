import SwiftUI
import AppKit

/// Inhale: what this breath will do. Kev can untick anything. The button reads Exhale.
struct PreviewView: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var settings: BreathSettings
    @State private var showProtected = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Inhale").font(Typeface.heading(30)).tracking(-0.6)
                        Text("Here is what this breath will do. Untick anything you want to keep open.")
                            .font(Typeface.body(15)).foregroundStyle(Paper.stone)
                    }
                    if settings.practiceRun {
                        HStack(spacing: 10) {
                            StatusMark(kind: .needsYou)
                            Text("Practice run is on, so nothing will be quit. Turn it off in Rules when you trust the list.")
                                .font(Typeface.body(13))
                        }
                    }

                    TabsPreviewSection()

                    group(.idle,
                          title: "Idle apps to quit",
                          note: "Not in front for \(Fmt.idleLabel(minutes: settings.idleMinutes)) or longer. Ticked.")
                    group(.recent,
                          title: "Used recently",
                          note: "In front within the last \(Fmt.idleLabel(minutes: settings.idleMinutes)). Left open unless you tick them.")
                    group(.unseen,
                          title: "Not seen in front yet",
                          note: "Deep Breath started watching \(Fmt.duration(since: ActivityTracker.shared.trackingStarted)) ago, so it cannot tell yet. Left open unless you tick them.")

                    protectedSection
                }
                .padding(32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Hairrule()
            HStack(spacing: 12) {
                Button("Exhale") { Task { await engine.exhale() } }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                Button("Cancel") { engine.cancel() }
                    .buttonStyle(PaperButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Text(summary).font(Typeface.mono(13)).foregroundStyle(Paper.stone)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 18)
        }
    }

    private var summary: String {
        let chosen = engine.candidates.filter { $0.selected && $0.group != .protected }
        let bytes = chosen.reduce(UInt64(0)) { $0 + $1.footprint }
        let tabCount = engine.tabCandidates.filter(\.selected).count
        let tabs = tabCount > 0 ? "\(tabCount) tab\(tabCount == 1 ? "" : "s") · " : ""
        return "\(tabs)\(chosen.count) app\(chosen.count == 1 ? "" : "s") to quit · \(Fmt.gbLabel(bytes))"
    }

    @ViewBuilder
    private func group(_ g: AppCandidate.Group, title: String, note: String) -> some View {
        let indices = engine.candidates.indices.filter { engine.candidates[$0].group == g }
        if !indices.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(Typeface.heading(19)).tracking(-0.2)
                Text(note).font(Typeface.body(13)).foregroundStyle(Paper.stone).padding(.top, 2)
                VStack(spacing: 0) {
                    ForEach(indices, id: \.self) { i in
                        AppRow(candidate: $engine.candidates[i])
                        if i != indices.last { Hairrule() }
                    }
                }
                .hairlinePanel()
                .padding(.top, 10)
            }
        }
    }

    private var protectedSection: some View {
        let list = engine.candidates.filter { $0.group == .protected }
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { showProtected.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showProtected ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Paper.stone)
                    Text("Stays protected (\(list.count))").font(Typeface.heading(19)).tracking(-0.2)
                }
            }
            .buttonStyle(.plain)
            if showProtected {
                VStack(spacing: 0) {
                    ForEach(list) { c in
                        HStack(spacing: 10) {
                            AppIcon(image: c.icon)
                            Text(c.name).font(Typeface.body(14))
                            Spacer()
                            Text(c.protectedBy?.note ?? "Keep list").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            Text(Fmt.gbLabel(c.footprint)).font(Typeface.mono(13)).foregroundStyle(Paper.stone)
                                .frame(width: 70, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        if c.id != list.last?.id { Hairrule() }
                    }
                }
                .hairlinePanel()
            }
        }
    }
}

struct AppRow: View {
    @Binding var candidate: AppCandidate
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            PaperCheckbox(isOn: $candidate.selected)
            AppIcon(image: candidate.icon)
            Text(candidate.name).font(Typeface.body(14))
            Spacer()
            Text(lastSeenText).font(Typeface.body(13)).foregroundStyle(Paper.stone)
            Text(Fmt.gbLabel(candidate.footprint))
                .font(Typeface.mono(13))
                .frame(width: 70, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(hovering ? Paper.hover : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { candidate.selected.toggle() }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }

    private var lastSeenText: String {
        guard let seen = candidate.lastSeen else { return "not seen in front" }
        if Date().timeIntervalSince(seen) < 60 { return "in front now" }
        return "in front \(Fmt.duration(since: seen)) ago"
    }
}

struct AppIcon: View {
    var image: NSImage?
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: 3).fill(Paper.line)
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// Stale tabs by browser: tick a whole browser or open it to untick single tabs.
struct TabsPreviewSection: View {
    @EnvironmentObject private var engine: BreathEngine
    @EnvironmentObject private var tabs: BrowserTabs
    @State private var open: Set<String> = []

    var body: some View {
        let browsers = Browser.allCases.filter { b in engine.tabCandidates.contains { $0.browser == b } }
        VStack(alignment: .leading, spacing: 0) {
            Text("Stale tabs").font(Typeface.heading(19)).tracking(-0.2)
            if tabs.connected.isEmpty {
                Text("Tab cleanup is not set up yet. Set it up in Rules, and stale tabs in Chrome and Edge will show here.")
                    .font(Typeface.body(13)).foregroundStyle(Paper.stone).padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if browsers.isEmpty {
                Text("No tabs have gone \(tabs.staleHours) hours without a look. Nothing to close.")
                    .font(Typeface.body(13)).foregroundStyle(Paper.stone).padding(.top, 2)
            } else {
                Text("Not looked at for \(tabs.staleHours) hours or more. Pinned tabs, tabs playing sound and kept sites stay open. Ticked.")
                    .font(Typeface.body(13)).foregroundStyle(Paper.stone).padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(browsers) { browser in
                        browserRow(browser)
                        if open.contains(browser.rawValue) {
                            ForEach(engine.tabCandidates.indices.filter { engine.tabCandidates[$0].browser == browser }, id: \.self) { i in
                                Hairrule()
                                TabRow(candidate: $engine.tabCandidates[i])
                            }
                        }
                        if browser != browsers.last { Hairrule() }
                    }
                }
                .hairlinePanel()
                .padding(.top, 10)
            }
        }
    }

    private func browserRow(_ browser: Browser) -> some View {
        let all = engine.tabCandidates.filter { $0.browser == browser }
        let chosen = all.filter(\.selected).count
        let allOn = Binding<Bool>(
            get: { chosen == all.count && !all.isEmpty },
            set: { on in
                for i in engine.tabCandidates.indices where engine.tabCandidates[i].browser == browser {
                    engine.tabCandidates[i].selected = on
                }
            })
        return HStack(spacing: 10) {
            PaperCheckbox(isOn: allOn)
            Text(browser.name).font(Typeface.body(14, weight: .semibold))
            Text("\(chosen) of \(all.count) stale tabs").font(Typeface.body(13)).foregroundStyle(Paper.stone)
            Spacer()
            Button(open.contains(browser.rawValue) ? "Hide tabs" : "Show tabs") {
                if open.contains(browser.rawValue) { open.remove(browser.rawValue) } else { open.insert(browser.rawValue) }
            }
            .buttonStyle(PaperButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

struct TabRow: View {
    @Binding var candidate: TabCandidate

    var body: some View {
        HStack(spacing: 10) {
            PaperCheckbox(isOn: $candidate.selected)
            VStack(alignment: .leading, spacing: 0) {
                Text(candidate.tab.title.isEmpty ? candidate.tab.host : candidate.tab.title)
                    .font(Typeface.body(13)).lineLimit(1)
                Text(candidate.tab.host).font(Typeface.body(12)).foregroundStyle(Paper.stone).lineLimit(1)
            }
            Spacer()
            Text("seen \(Fmt.duration(since: candidate.tab.lastSeenDate)) ago")
                .font(Typeface.mono(12)).foregroundStyle(Paper.stone)
        }
        .padding(.leading, 38)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { candidate.selected.toggle() }
    }
}
