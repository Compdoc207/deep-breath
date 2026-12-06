import AppKit
import SwiftUI

struct SweepCard: Identifiable {
    let item: SweepItem
    var suggestion: SweepSuggestion
    var id: String { item.id }
}

struct SweepClash: Identifiable {
    let card: SweepCard
    let choice: SweepChoice
    let subfolder: String?
    let destination: URL
    var id: String { destination.path }
}

/// The Desktop sweep. The first one is a learning run where Kev decides, card by card, in rounds of 10.
/// Later runs file what rules and strong signals cover, and keep the rest in a short "Needs you" list.
@MainActor
final class SweepEngine: ObservableObject {
    enum Stage: Equatable { case idle, scanning, homes, cards, roundDone, clash, results }

    @Published var stage: Stage = .idle
    @Published private(set) var cards: [SweepCard] = []
    @Published private(set) var position = 0
    @Published private(set) var homeCandidates: [[HomeCandidate]] = []
    @Published var pendingClash: SweepClash?
    @Published private(set) var lockedCount = 0
    @Published private(set) var waitingCount = 0
    @Published private(set) var autoFiled: [String] = []
    @Published private(set) var reflection: Reflection?
    @Published private(set) var desktopAtStart = 0
    @Published private(set) var filedThisSweep: [String: Int] = [:]
    @Published private(set) var left = 0
    @Published private(set) var lastMessage: String?

    let store: SweepStore
    let settings: BreathSettings
    let journal: Journal
    let roundSize = 10
    private var runID: UUID?
    private var roundStart = 0
    private var locked: Set<String> = []

    init(store: SweepStore, settings: BreathSettings, journal: Journal) {
        self.store = store
        self.settings = settings
        self.journal = journal
    }

    var active: Bool { stage != .idle }
    var isLearningRun: Bool { !store.learned }
    var current: SweepCard? { cards.indices.contains(position) ? cards[position] : nil }
    var roundNumber: Int { roundStart / roundSize + 1 }
    var leftInRound: Int { min(roundSize, cards.count - roundStart) - (position - roundStart) }
    var remaining: Int { max(0, cards.count - position) }

    // MARK: Start

    func start() async {
        guard stage == .idle else { return }
        stage = .scanning
        filedThisSweep = [:]
        autoFiled = []
        left = 0
        lastMessage = nil
        desktopAtStart = SweepScanner.desktopCount()

        let result = await Task.detached(priority: .userInitiated) { SweepScanner.scan() }.value
        lockedCount = result.lockedCount
        waitingCount = result.waitingCount
        let roots = [SweepFiles.desktop, SweepFiles.downloads]
        locked = await Task.detached(priority: .utility) { SweepSafety.lockedPaths(scanning: roots) }.value

        let businesses = store.businesses, rules = store.rules
        let all = await Task.detached(priority: .userInitiated) {
            result.items.map { SweepCard(item: $0, suggestion: SweepClassifier.suggest($0, businesses: businesses, rules: rules)) }
        }.value
        runID = store.startRun()

        if !store.homesChosen {
            let businesses = store.businesses, locked = self.locked
            homeCandidates = await Task.detached(priority: .userInitiated) {
                HomeSurvey.candidates(businesses: businesses, locked: locked)
            }.value
            cards = all
            position = 0
            roundStart = 0
            stage = .homes
            return
        }

        if store.learned {
            // Fast run: file what is covered, keep the rest for Kev.
            var needsYou: [SweepCard] = []
            for card in all {
                if card.suggestion.strong, card.suggestion.choice != .leave {
                    if !file(card, choice: card.suggestion.choice, subfolder: card.suggestion.subfolder, makeRule: false, quiet: true) {
                        needsYou.append(card)
                    }
                } else {
                    needsYou.append(card)
                }
            }
            cards = needsYou
        } else {
            cards = all
        }
        position = 0
        roundStart = 0
        stage = cards.isEmpty ? .results : .cards
        if stage == .results { finish() }
    }

    // MARK: Homes

    func chooseHome(_ path: String, for index: Int) {
        store.setHome(path, for: index)
    }

    /// Makes Documents > Business name and uses it.
    func createHome(for index: Int) {
        let url = SweepFiles.documents.appendingPathComponent(store.businesses[index].name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        store.setHome(url.path, for: index)
    }

    func homesDone() {
        guard store.homesChosen else { return }
        stage = .scanning
        // Re-suggest with homes known, so subfolders can be offered. Reading PDFs runs in the background.
        let items = cards.map { $0.item }
        let businesses = store.businesses, rules = store.rules
        Task {
            let fresh = await Task.detached(priority: .userInitiated) {
                items.map { SweepCard(item: $0, suggestion: SweepClassifier.suggest($0, businesses: businesses, rules: rules)) }
            }.value
            cards = fresh
            position = 0
            roundStart = 0
            stage = cards.isEmpty ? .results : .cards
            if stage == .results { finish() }
        }
    }

    // MARK: Cards

    func choose(_ choice: SweepChoice, subfolder: String?, makeRule: Bool) {
        guard let card = current else { return }
        if makeRule {
            store.addRule(SweepRule(token: card.suggestion.ruleToken, choice: choice, subfolder: subfolder))
        }
        if file(card, choice: choice, subfolder: subfolder, makeRule: makeRule, quiet: false) {
            advance()
        }
    }

    func resolveClash(_ how: ClashChoice) {
        guard let clash = pendingClash, let runID else { return }
        let fm = FileManager.default
        let source = clash.card.item.url
        do {
            switch how {
            case .overwrite:
                // The file already there goes to Archive > Replaced, never the Trash.
                let replaced = SweepFiles.archive.appendingPathComponent("Replaced", isDirectory: true)
                try fm.createDirectory(at: replaced, withIntermediateDirectories: true)
                var aside = replaced.appendingPathComponent(clash.destination.lastPathComponent)
                if fm.fileExists(atPath: aside.path) { aside = SweepFiles.freeName(for: aside, suffix: SweepFiles.todayStamp()) }
                try fm.moveItem(at: clash.destination, to: aside)
                store.log(MoveRecord(from: clash.destination.path, to: aside.path, trashed: false), in: runID)
                try fm.moveItem(at: source, to: clash.destination)
                store.log(MoveRecord(from: source.path, to: clash.destination.path, trashed: false), in: runID)
            case .rename:
                let renamed = SweepFiles.freeName(for: clash.destination, suffix: SweepFiles.todayStamp())
                try fm.moveItem(at: source, to: renamed)
                store.log(MoveRecord(from: source.path, to: renamed.path, trashed: false), in: runID)
            case .archive:
                try fm.createDirectory(at: SweepFiles.archive, withIntermediateDirectories: true)
                var target = SweepFiles.archive.appendingPathComponent(source.lastPathComponent)
                if fm.fileExists(atPath: target.path) { target = SweepFiles.freeName(for: target, suffix: SweepFiles.todayStamp()) }
                try fm.moveItem(at: source, to: target)
                store.log(MoveRecord(from: source.path, to: target.path, trashed: false), in: runID)
            }
            count(clash.choice)
        } catch {
            lastMessage = "\(source.lastPathComponent) could not move: \(error.localizedDescription)"
        }
        pendingClash = nil
        stage = .cards
        advance()
    }

    enum ClashChoice { case overwrite, rename, archive }

    private func advance() {
        position += 1
        if position >= cards.count {
            stage = .results
            finish()
        } else if position - roundStart >= roundSize {
            endRound()
        }
    }

    private func endRound() {
        reflection = settings.reflections ? Reflections.next(journal: journal) : nil
        Chimes.shared.enabled = settings.chimes
        Chimes.shared.play([698.46, 880.0])   // a brighter two-note chime ends each round
        stage = .roundDone
    }

    func oneMoreRound() {
        roundStart = position
        stage = .cards
    }

    func doneForNow() {
        stage = .results
        finish()
    }

    private func finish() {
        if let runID { store.dropEmptyRun(runID) }
        if isLearningRun && position >= cards.count { store.learned = true }
        if reflection == nil, settings.reflections { reflection = Reflections.next(journal: journal) }
        Chimes.shared.enabled = settings.chimes
        Chimes.shared.finish()
    }

    func close() {
        stage = .idle
        cards = []
        position = 0
        reflection = nil
        runID = nil
    }

    func undoLastSweep() -> Int {
        guard let run = store.runs.first(where: { !$0.undone }) else { return 0 }
        return store.undo(run.id)
    }

    // MARK: Moving

    /// Moves one item for a choice. Returns false when it stopped for a name clash (or failed).
    @discardableResult
    private func file(_ card: SweepCard, choice: SweepChoice, subfolder: String?, makeRule: Bool, quiet: Bool) -> Bool {
        guard let runID else { return false }
        let fm = FileManager.default
        let source = card.item.url
        var folder: URL?
        switch choice {
        case .leave:
            left += 1
            return true
        case .trash:
            var resulting: NSURL?
            do {
                try fm.trashItem(at: source, resultingItemURL: &resulting)
                store.log(MoveRecord(from: source.path, to: (resulting as URL?)?.path ?? "", trashed: true), in: runID)
                count(choice)
                if quiet { autoFiled.append("\(card.item.name) to the Trash") }
            } catch {
                lastMessage = "\(card.item.name) could not go to the Trash: \(error.localizedDescription)"
            }
            return true
        case .archive:
            folder = SweepFiles.archive
        case .business(let i):
            guard store.businesses.indices.contains(i), let home = store.businesses[i].home else { return false }
            folder = URL(fileURLWithPath: home, isDirectory: true)
        }
        guard var target = folder else { return false }
        if let subfolder, !subfolder.isEmpty { target = target.appendingPathComponent(subfolder, isDirectory: true) }
        guard !SweepFiles.isCloud(target) else {
            lastMessage = "\(target.lastPathComponent) is in a cloud folder, so nothing was filed there."
            return true
        }
        do {
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            let destination = target.appendingPathComponent(source.lastPathComponent)
            if fm.fileExists(atPath: destination.path) {
                // A fast run leaves clashes for Kev; the card run stops and asks.
                if quiet { return false }
                pendingClash = SweepClash(card: card, choice: choice, subfolder: subfolder, destination: destination)
                stage = .clash
                return false
            }
            try fm.moveItem(at: source, to: destination)
            store.log(MoveRecord(from: source.path, to: destination.path, trashed: false), in: runID)
            count(choice)
            if quiet { autoFiled.append("\(card.item.name) to \(label(choice, subfolder))") }
        } catch {
            lastMessage = "\(card.item.name) could not move: \(error.localizedDescription)"
        }
        return true
    }

    private func count(_ choice: SweepChoice) {
        let key: String
        switch choice {
        case .business(let i): key = store.businesses[i].name
        case .archive: key = "Archive"
        case .trash: key = "Trash"
        case .leave: key = "Left"
        }
        filedThisSweep[key, default: 0] += 1
    }

    func label(_ choice: SweepChoice, _ subfolder: String?) -> String {
        let base: String
        switch choice {
        case .business(let i): base = store.businesses.indices.contains(i) ? store.businesses[i].name : "Home"
        case .archive: base = "Archive"
        case .trash: base = "Trash"
        case .leave: base = "Leave on Desktop"
        }
        if let subfolder, !subfolder.isEmpty { return "\(base) > \(subfolder)" }
        return base
    }
}
