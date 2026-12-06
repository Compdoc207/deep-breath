import Foundation

struct JournalEntry: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var reflection: Reflection
    var note: String
}

/// The one-line journal and favourite reflections. Kept only on this Mac.
final class Journal: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []
    @Published private(set) var favourites: [Reflection] = []
    /// About one breath in three draws from favourites.
    @Published var preferFavourites: Bool {
        didSet { UserDefaults.standard.set(preferFavourites, forKey: "journal.preferFavourites") }
    }

    private struct Saved: Codable {
        var entries: [JournalEntry]
        var favourites: [Reflection]
    }
    private let file = "journal.json"

    init() {
        preferFavourites = UserDefaults.standard.object(forKey: "journal.preferFavourites") as? Bool ?? true
        if let saved = LocalStore.load(Saved.self, from: file) {
            entries = saved.entries
            favourites = saved.favourites
        }
    }

    func add(note: String, for reflection: Reflection) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        entries.insert(JournalEntry(date: Date(), reflection: reflection, note: trimmed), at: 0)
        save()
    }

    func remove(_ entry: JournalEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func isFavourite(_ reflection: Reflection) -> Bool { favourites.contains(reflection) }

    func toggleFavourite(_ reflection: Reflection) {
        if let i = favourites.firstIndex(of: reflection) {
            favourites.remove(at: i)
        } else {
            favourites.insert(reflection, at: 0)
        }
        save()
    }

    var thisWeek: [JournalEntry] {
        let cutoff = Date().addingTimeInterval(-7 * 24 * 3600)
        return entries.filter { $0.date >= cutoff }
    }

    private func save() {
        LocalStore.save(Saved(entries: entries, favourites: favourites), to: file)
    }
}
