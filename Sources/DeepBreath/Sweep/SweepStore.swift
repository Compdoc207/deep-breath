import Foundation

/// A business the sweep files into, with the words that point to it and its chosen home folder.
struct Business: Codable, Identifiable, Hashable {
    var name: String
    var keywords: [String]
    var home: String?
    var id: String { name }

    static let defaults: [Business] = [
        Business(name: "T Raye Trucking",
                 keywords: ["traye", "t raye", "bol", "bill of lading", "rate con", "ratecon", "rate confirmation",
                            "lumper", "ifta", "reefer", "vektor", "freight", "dispatch", "trucking", "settlement",
                            "fuel receipt", "pod", "load confirmation"]),
        Business(name: "Computer Doctor",
                 keywords: ["computer doctor", "computerdoctor", "repairdesk", "repair desk", "ticket", "syncro",
                            "ninjaone", "ninja one", "bis", "work order", "diagnostic", "repair"]),
        Business(name: "Personal",
                 keywords: ["personal", "family", "kids", "house", "medical", "taxes", "tax return", "insurance",
                            "vacation", "photos"]),
    ]
}

/// The choices on each card. Keys 1 to 6 pick them.
enum SweepChoice: Codable, Hashable {
    case business(Int)
    case archive
    case trash
    case leave

    var key: Character {
        switch self {
        case .business(let i): return Character("\(i + 1)")
        case .archive: return "4"
        case .trash: return "5"
        case .leave: return "6"
        }
    }
}

/// "Do this for files like this": a word or file kind, and where such files go.
struct SweepRule: Codable, Hashable, Identifiable {
    var token: String
    var choice: SweepChoice
    var subfolder: String?
    var id: String { token }
}

struct MoveRecord: Codable, Hashable {
    var from: String
    var to: String
    var trashed: Bool
}

struct SweepRun: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var moves: [MoveRecord]
    var undone = false
}

/// Homes, rules and the log of every move, kept in Application Support so any sweep can be undone.
final class SweepStore: ObservableObject {
    @Published var businesses: [Business] { didSet { save() } }
    @Published private(set) var rules: [SweepRule] { didSet { save() } }
    @Published private(set) var runs: [SweepRun] { didSet { save() } }
    /// The first sweep (the learning run) has been finished at least once.
    @Published var learned: Bool { didSet { save() } }

    private struct Saved: Codable {
        var businesses: [Business]
        var rules: [SweepRule]
        var runs: [SweepRun]
        var learned: Bool
    }
    private let file = "sweep.json"
    private var loading = true

    init() {
        let saved = LocalStore.load(Saved.self, from: file)
        businesses = saved?.businesses ?? Business.defaults
        rules = saved?.rules ?? []
        runs = saved?.runs ?? []
        learned = saved?.learned ?? false
        loading = false
    }

    var homesChosen: Bool { businesses.allSatisfy { $0.home != nil } }

    func setHome(_ path: String, for index: Int) {
        guard businesses.indices.contains(index) else { return }
        businesses[index].home = path
    }

    func addRule(_ rule: SweepRule) {
        rules.removeAll { $0.token == rule.token }
        rules.append(rule)
    }

    func removeRule(_ rule: SweepRule) { rules.removeAll { $0.id == rule.id } }

    func startRun() -> UUID {
        let run = SweepRun(date: Date(), moves: [])
        runs.insert(run, at: 0)
        if runs.count > 50 { runs.removeLast(runs.count - 50) }
        return run.id
    }

    func log(_ move: MoveRecord, in runID: UUID) {
        guard let i = runs.firstIndex(where: { $0.id == runID }) else { return }
        runs[i].moves.append(move)
    }

    func dropEmptyRun(_ runID: UUID) {
        runs.removeAll { $0.id == runID && $0.moves.isEmpty }
    }

    /// Puts every move of a sweep back, newest first. Returns how many items came back.
    @discardableResult
    func undo(_ runID: UUID) -> Int {
        guard let i = runs.firstIndex(where: { $0.id == runID }), !runs[i].undone else { return 0 }
        let fm = FileManager.default
        var restored = 0
        for move in runs[i].moves.reversed() {
            let source = URL(fileURLWithPath: move.to)
            guard fm.fileExists(atPath: source.path) else { continue }
            var target = URL(fileURLWithPath: move.from)
            if fm.fileExists(atPath: target.path) {
                target = SweepFiles.freeName(for: target, suffix: "restored")
            }
            try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? fm.moveItem(at: source, to: target)) != nil { restored += 1 }
        }
        runs[i].undone = true
        return restored
    }

    private func save() {
        guard !loading else { return }
        LocalStore.save(Saved(businesses: businesses, rules: rules, runs: runs, learned: learned), to: file)
    }
}
