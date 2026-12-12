import SwiftUI
import AppKit
import QuickLookThumbnailing

struct SweepView: View {
    @EnvironmentObject private var sweep: SweepEngine

    var body: some View {
        Group {
            switch sweep.stage {
            case .idle, .scanning:
                VStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text("Locking repos and AI folders, then looking at the Desktop and Downloads")
                        .font(Typeface.body(14)).foregroundStyle(Paper.stone)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .homes: HomesView()
            case .cards: CardView()
            case .roundDone: RoundDoneView()
            case .clash: ClashView()
            case .results: SweepResultsView()
            }
        }
    }
}

// MARK: - Homes

struct HomesView: View {
    @EnvironmentObject private var sweep: SweepEngine
    @EnvironmentObject private var store: SweepStore

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Homes").font(Typeface.heading(30)).tracking(-0.6)
                        Text("Pick one folder for each part of your life. These are folders you already have, scored by their names and what is inside. Subfolders inside a home become filing places too.")
                            .font(Typeface.body(15)).foregroundStyle(Paper.stone)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if SweepFiles.desktopInICloud {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            StatusMark(kind: .needsYou)
                            Text("Your Desktop and Documents sync to iCloud, so these files also live in iCloud. Deep Breath files them where they are and never moves anything into other cloud folders.")
                                .font(Typeface.body(13)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ForEach(Array(store.businesses.enumerated()), id: \.offset) { i, business in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(business.name).font(Typeface.heading(21))
                            VStack(spacing: 0) {
                                let list = sweep.homeCandidates.indices.contains(i) ? sweep.homeCandidates[i] : []
                                if list.isEmpty {
                                    Text("No existing folder looks like \(business.name) yet.")
                                        .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(14)
                                    Hairrule()
                                }
                                ForEach(list) { c in
                                    HomeRow(candidate: c, chosen: business.home == c.path) { sweep.chooseHome(c.path, for: i) }
                                    Hairrule()
                                }
                                let created = SweepFiles.documents.appendingPathComponent(business.name).path
                                HStack(spacing: 10) {
                                    Text(business.home == created ? "Using Documents > \(business.name)" : "Or make a new folder: Documents > \(business.name)")
                                        .font(Typeface.body(14))
                                    Spacer()
                                    if business.home == created {
                                        StatusMark(kind: .done)
                                    } else {
                                        Button("Create it") { sweep.createHome(for: i) }.buttonStyle(PaperButtonStyle(compact: true))
                                    }
                                }
                                .padding(.horizontal, 14).padding(.vertical, 10)
                            }
                            .hairlinePanel()
                        }
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hairrule()
            HStack(spacing: 12) {
                Button("Start filing") { sweep.homesDone() }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .disabled(!store.homesChosen)
                    .keyboardShortcut(.defaultAction)
                Button("Not now") { sweep.close() }.buttonStyle(PaperButtonStyle())
                Spacer()
                Text("\(sweep.cards.count) items to look at").font(Typeface.mono(13)).foregroundStyle(Paper.stone)
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
        }
    }
}

struct HomeRow: View {
    let candidate: HomeCandidate
    let chosen: Bool
    let onChoose: () -> Void
    @State private var peeking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(candidate.name).font(Typeface.body(14, weight: .semibold))
                Text(candidate.shortPath).font(Typeface.mono(12)).foregroundStyle(Paper.stone).lineLimit(1).truncationMode(.middle)
                Text(candidate.reason).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                if !candidate.samples.isEmpty {
                    Text(candidate.samples.joined(separator: " · ")).font(Typeface.body(12)).foregroundStyle(Paper.stone).lineLimit(1)
                }
            }
            Spacer()
            Button(peeking ? "Hide" : "Look inside") { peeking.toggle() }
                .buttonStyle(PaperButtonStyle(compact: true))
            if chosen {
                HStack(spacing: 6) { StatusMark(kind: .done); Text("Chosen").font(Typeface.body(13)) }
            } else {
                Button("Use this", action: onChoose).buttonStyle(PaperButtonStyle(compact: true))
            }
        }
        if peeking {
            FolderPeek(root: URL(fileURLWithPath: candidate.path, isDirectory: true), maxHeight: 200)
        }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}

// MARK: - Cards

struct CardView: View {
    @EnvironmentObject private var sweep: SweepEngine
    @EnvironmentObject private var store: SweepStore
    @State private var makeRule = false
    @State private var peeking = false
    @State private var newFolderFor: Int?
    @State private var newFolderName = ""

    var body: some View {
        if let card = sweep.current {
            VStack(spacing: 0) {
                progress
                Hairrule()
                ScrollView {
                    HStack(alignment: .top, spacing: 32) {
                        Thumbnail(url: card.item.url)
                            .frame(width: 280, height: 280)
                            .hairlinePanel()
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(card.item.name).font(Typeface.heading(24)).tracking(-0.4)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(meta(card.item)).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                HStack(spacing: 8) {
                                    if card.item.isFolder {
                                        Button(peeking ? "Hide contents" : "Look inside") { peeking.toggle() }
                                            .buttonStyle(PaperButtonStyle(compact: true))
                                    }
                                    if !(card.item.isFolder && peeking) {
                                        Button("Show in Finder") {
                                            NSWorkspace.shared.activateFileViewerSelecting([card.item.url])
                                        }
                                        .buttonStyle(PaperButtonStyle(compact: true))
                                    }
                                }
                                .padding(.top, 6)
                                if card.item.isFolder && peeking {
                                    FolderPeek(root: card.item.url, maxHeight: 220)
                                        .padding(.top, 6)
                                }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Suggested: \(sweep.label(card.suggestion.choice, card.suggestion.subfolder))")
                                    .font(Typeface.body(15, weight: .semibold))
                                Text(card.suggestion.reason).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            }
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) { Rectangle().fill(Paper.line).frame(width: 2) }

                            choices(card)

                            HStack(spacing: 10) {
                                folderMenu(card)
                                Spacer()
                            }
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                PaperCheckbox(isOn: $makeRule)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Do this for files like this").font(Typeface.body(14, weight: .semibold))
                                    Text(ruleText(card.suggestion.ruleToken)).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                }
                            }
                            if let message = sweep.lastMessage {
                                Text(message).font(Typeface.body(13)).foregroundStyle(Paper.terra)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(32)
                }
                Hairrule()
                HStack {
                    Button("Done for now") { sweep.doneForNow() }.buttonStyle(PaperButtonStyle())
                    Spacer()
                    Text("Keys 1 to 6 pick a choice").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                }
                .padding(.horizontal, 32).padding(.vertical, 16)
            }
            .alert("New subfolder", isPresented: Binding(get: { newFolderFor != nil }, set: { if !$0 { newFolderFor = nil } })) {
                TextField("Name, such as Rate Confirmations", text: $newFolderName)
                Button("File it there") {
                    if let i = newFolderFor, !newFolderName.trimmingCharacters(in: .whitespaces).isEmpty {
                        pick(.business(i), subfolder: newFolderName.trimmingCharacters(in: .whitespaces))
                    }
                    newFolderName = ""
                }
                Button("Cancel", role: .cancel) { newFolderName = "" }
            }
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(sweep.isLearningRun ? "Learning run · round \(sweep.roundNumber)" : "Needs you · round \(sweep.roundNumber)")
                    .font(Typeface.body(13, weight: .semibold))
                Spacer()
                Text("\(sweep.leftInRound) left in this round · \(sweep.remaining) in all").font(Typeface.mono(12)).foregroundStyle(Paper.stone)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Paper.line)
                    Rectangle().fill(Paper.moss)
                        .frame(width: g.size.width * Double(sweep.position) / Double(max(1, sweep.cards.count)))
                }
            }
            .frame(height: 3)
            .animation(.easeOut(duration: 0.15), value: sweep.position)
        }
        .padding(.horizontal, 32).padding(.vertical, 14)
    }

    private func choices(_ card: SweepCard) -> some View {
        let options: [SweepChoice] = store.businesses.indices.map { .business($0) } + [.archive, .trash, .leave]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(options, id: \.self) { option in
                let suggested = option == card.suggestion.choice
                Button {
                    pick(option, subfolder: suggested ? card.suggestion.subfolder : nil)
                } label: {
                    HStack(spacing: 8) {
                        Text(String(option.key)).font(Typeface.mono(12))
                            .opacity(0.7)
                        Text(sweep.label(option, suggested ? card.suggestion.subfolder : nil)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PaperButtonStyle(primary: suggested))
                .keyboardShortcut(KeyEquivalent(option.key), modifiers: [])
            }
        }
    }

    private func folderMenu(_ card: SweepCard) -> some View {
        Menu {
            ForEach(Array(store.businesses.enumerated()), id: \.offset) { i, b in
                if let home = b.home {
                    Section(b.name) {
                        Button("\(b.name) (top level)") { pick(.business(i), subfolder: nil) }
                        ForEach(SweepClassifier.subfolders(of: home), id: \.self) { sub in
                            Button(sub) { pick(.business(i), subfolder: sub) }
                        }
                        Button("New subfolder in \(b.name)…") { newFolderFor = i }
                    }
                }
            }
        } label: {
            Text("Choose a subfolder").font(Typeface.body(13, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func pick(_ choice: SweepChoice, subfolder: String?) {
        sweep.choose(choice, subfolder: subfolder, makeRule: makeRule)
        makeRule = false
        peeking = false
    }

    private func meta(_ item: SweepItem) -> String {
        var parts = ["On the \(item.place.name)"]
        if let m = item.modified { parts.append("changed \(m.formatted(date: .abbreviated, time: .omitted))") }
        parts.append(item.isFolder ? "folder of \(item.itemCount) item\(item.itemCount == 1 ? "" : "s")" : Fmt.gbLabel(item.size))
        if let host = item.whereFrom.compactMap({ URL(string: $0)?.host }).first { parts.append("from \(host)") }
        return parts.joined(separator: " · ")
    }

    private func ruleText(_ token: String) -> String {
        if token.hasPrefix("word:") { return "Files named with \u{201C}\(token.dropFirst(5))\u{201D} go the same way next time." }
        let parts = token.dropFirst(5).split(separator: "|")
        let kind = parts.first.map { $0.uppercased() } ?? "these"
        let from = parts.count > 1 ? " from \(parts[1].replacingOccurrences(of: "from:", with: ""))" : ""
        return "\(kind) files\(from) go the same way next time."
    }
}

/// A Quick Look picture of the file, or its Finder icon while that loads.
struct Thumbnail: View {
    let url: URL
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).padding(12)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit).padding(60)
            }
        }
        .task(id: url) {
            image = nil
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 320, height: 320),
                                                       scale: 2, representationTypes: .thumbnail)
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                image = rep.nsImage
            }
        }
    }
}

// MARK: - Round done

struct RoundDoneView: View {
    @EnvironmentObject private var sweep: SweepEngine

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Round \(sweep.roundNumber) done").font(Typeface.heading(30)).tracking(-0.6)
                        Text("The Desktop had \(sweep.desktopAtStart) items. It has \(SweepScanner.desktopCount()) now. \(sweep.remaining) left to look at.")
                            .font(Typeface.body(15)).foregroundStyle(Paper.stone)
                    }
                    FiledSummary()
                    if let r = sweep.reflection {
                        ReflectionView(reflection: r, label: "Clear the desk, clear the mind")
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hairrule()
            HStack(spacing: 12) {
                Button("One more round") { sweep.oneMoreRound() }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                Button("Done for now") { sweep.doneForNow() }.buttonStyle(PaperButtonStyle())
                Spacer()
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
        }
    }
}

struct FiledSummary: View {
    @EnvironmentObject private var sweep: SweepEngine

    var body: some View {
        let keys: [String] = sweep.filedThisSweep.keys.sorted { (sweep.filedThisSweep[$0] ?? 0) > (sweep.filedThisSweep[$1] ?? 0) }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(keys, id: \.self) { key in
                let n = sweep.filedThisSweep[key] ?? 0
                HStack(spacing: 8) {
                    StatusMark(kind: .done)
                    Text(key == "Trash" ? "\(n) to the Trash" : "\(n) filed to \(key)").font(Typeface.body(14))
                }
            }
            if sweep.left > 0 {
                HStack(spacing: 8) {
                    StatusMark(kind: .soft)
                    Text("\(sweep.left) left on the Desktop").font(Typeface.body(14))
                }
            }
        }
    }
}

// MARK: - Name clash

struct ClashView: View {
    @EnvironmentObject private var sweep: SweepEngine

    var body: some View {
        if let clash = sweep.pendingClash {
            let incoming = clash.card.item.url
            let existing = clash.destination
            let a = attrs(incoming)
            let b = attrs(existing)
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Same name already there").font(Typeface.heading(30)).tracking(-0.6)
                            Text("\(existing.deletingLastPathComponent().lastPathComponent) already has a \(existing.lastPathComponent). \(identical(incoming, existing) ? "The contents are identical." : "The contents differ.")")
                                .font(Typeface.body(15)).foregroundStyle(Paper.stone)
                        }
                        HStack(alignment: .top, spacing: 24) {
                            side("From the \(clash.card.item.place.name)", url: incoming, attrs: a, newer: (a.0 ?? .distantPast) > (b.0 ?? .distantPast))
                            side("Already in \(existing.deletingLastPathComponent().lastPathComponent)", url: existing, attrs: b, newer: (b.0 ?? .distantPast) > (a.0 ?? .distantPast))
                        }
                    }
                    .padding(32)
                }
                Hairrule()
                HStack(spacing: 12) {
                    Button("Overwrite") { sweep.resolveClash(.overwrite) }.buttonStyle(PaperButtonStyle(primary: true))
                    Button("Rename with today's date") { sweep.resolveClash(.rename) }.buttonStyle(PaperButtonStyle())
                    Button("Archive the new one") { sweep.resolveClash(.archive) }.buttonStyle(PaperButtonStyle())
                    Spacer()
                    Text("Overwrite moves the old one to Archive, not the Trash.").font(Typeface.body(12)).foregroundStyle(Paper.stone)
                }
                .padding(.horizontal, 32).padding(.vertical, 18)
            }
        }
    }

    private func side(_ title: String, url: URL, attrs: (Date?, UInt64), newer: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                if newer {
                    Text("Newer").font(Typeface.body(12, weight: .semibold)).foregroundStyle(Paper.moss)
                        .padding(.horizontal, 7).padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Paper.moss, lineWidth: 1))
                }
            }
            Thumbnail(url: url).frame(width: 220, height: 220).hairlinePanel()
            Text(attrs.0.map { "Changed \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "").font(Typeface.body(13))
            Text(Fmt.gbLabel(attrs.1)).font(Typeface.mono(13)).foregroundStyle(Paper.stone)
        }
    }

    private func attrs(_ url: URL) -> (Date?, UInt64) {
        let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return (v?.contentModificationDate, UInt64(v?.fileSize ?? 0))
    }

    private func identical(_ a: URL, _ b: URL) -> Bool {
        let sa = attrs(a).1, sb = attrs(b).1
        guard sa == sb, sa < 200_000_000 else { return false }
        return FileManager.default.contentsEqual(atPath: a.path, andPath: b.path)
    }
}

// MARK: - Results

struct SweepResultsView: View {
    @EnvironmentObject private var sweep: SweepEngine
    @State private var undone: Int?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(undone == nil ? "Swept" : "Put back").font(Typeface.heading(30)).tracking(-0.6)
                        Text(undone.map { "\($0) items went back where they were." }
                             ?? "The Desktop had \(sweep.desktopAtStart) items. It has \(SweepScanner.desktopCount()) now.")
                            .font(Typeface.body(15)).foregroundStyle(Paper.stone)
                    }
                    if undone == nil {
                        FiledSummary()
                        VStack(alignment: .leading, spacing: 6) {
                            if !sweep.autoFiled.isEmpty {
                                Text("Filed by your rules").font(Typeface.heading(19))
                                ForEach(sweep.autoFiled.prefix(30), id: \.self) { line in
                                    HStack(spacing: 8) { StatusMark(kind: .done); Text(line).font(Typeface.body(13)) }
                                }
                                if sweep.autoFiled.count > 30 {
                                    Text("and \(sweep.autoFiled.count - 30) more").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                }
                            }
                            if sweep.lockedCount > 0 {
                                line("\(sweep.lockedCount) repo or AI folder\(sweep.lockedCount == 1 ? "" : "s") locked and left alone")
                            }
                            if sweep.waitingCount > 0 {
                                line("\(sweep.waitingCount) item\(sweep.waitingCount == 1 ? "" : "s") waiting: open in an app, still downloading or downloaded today")
                            }
                            if sweep.remaining > 0 {
                                line("\(sweep.remaining) item\(sweep.remaining == 1 ? "" : "s") still to look at next time")
                            }
                        }
                        if let r = sweep.reflection {
                            ReflectionView(reflection: r, label: "Clear the desk, clear the mind")
                        }
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hairrule()
            HStack(spacing: 12) {
                Button("Done") { sweep.close() }
                    .buttonStyle(PaperButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                if undone == nil {
                    Button("Undo this sweep") { undone = sweep.undoLastSweep() }.buttonStyle(PaperButtonStyle())
                }
                Spacer()
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
        }
    }

    private func line(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            StatusMark(kind: .soft)
            Text(text).font(Typeface.body(13)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
