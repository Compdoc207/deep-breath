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
        return "\(chosen.count) to quit · \(Fmt.gbLabel(bytes))"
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
