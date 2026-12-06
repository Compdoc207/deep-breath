import Foundation
import AppKit

/// Apps Deep Breath never closes. Each entry is either an app name (matched as whole words,
/// case ignored, so "ChatGPT" also covers future ChatGPT helper apps) or a bundle ID prefix
/// (anything with a dot and no spaces, such as "com.jetbrains.").
final class KeepList: ObservableObject {
    struct Entry: Codable, Hashable, Identifiable {
        var term: String
        var note: String
        var id: String { term.lowercased() }
    }

    static let defaults: [Entry] = [
        Entry(term: "Claude", note: "AI"),
        Entry(term: "ChatGPT", note: "AI, every ChatGPT app"),
        Entry(term: "Grok", note: "AI, every Grok app"),
        Entry(term: "Terminal", note: "Terminal"),
        Entry(term: "com.googlecode.iterm2", note: "Terminal: iTerm"),
        Entry(term: "Warp", note: "Terminal"),
        Entry(term: "Ghostty", note: "Terminal"),
        Entry(term: "com.microsoft.VSCode", note: "Code editor: VS Code"),
        Entry(term: "Visual Studio Code", note: "Code editor"),
        Entry(term: "Cursor", note: "Code editor"),
        Entry(term: "Windsurf", note: "Code editor"),
        Entry(term: "Xcode", note: "Code editor"),
        Entry(term: "Zed", note: "Code editor"),
        Entry(term: "Sublime Text", note: "Code editor"),
        Entry(term: "Nova", note: "Code editor"),
        Entry(term: "BBEdit", note: "Code editor"),
        Entry(term: "com.jetbrains.", note: "Code editors: JetBrains"),
        Entry(term: "Vektor", note: "Work: Vektor"),
        Entry(term: "RepairDesk", note: "Work: RepairDesk"),
        Entry(term: "Screen Sharing", note: "Remote help"),
        Entry(term: "com.apple.ScreenSharing", note: "Remote help"),
        Entry(term: "Finder", note: "System"),
        // Browsers stay open until the tab phase can close stale tabs inside them.
        Entry(term: "Google Chrome", note: "Browser, until tab cleanup arrives"),
        Entry(term: "Safari", note: "Browser, until tab cleanup arrives"),
        Entry(term: "Microsoft Edge", note: "Browser, until tab cleanup arrives"),
    ]

    private static let storeKey = "keepList.v1"

    @Published var entries: [Entry] { didSet { save() } }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storeKey),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        } else {
            entries = Self.defaults
        }
    }

    func add(_ term: String) {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !entries.contains(where: { $0.id == t.lowercased() }) else { return }
        entries.append(Entry(term: t, note: "Added by you"))
    }

    func remove(_ entry: Entry) { entries.removeAll { $0.id == entry.id } }
    func resetToDefaults() { entries = Self.defaults }

    /// Returns the keep-list entry that protects this app, if any.
    func protecting(name: String, bundleID: String?) -> Entry? {
        let selfID = Bundle.main.bundleIdentifier
        if let b = bundleID, let selfID, b == selfID { return Entry(term: "Deep Breath", note: "This app") }
        if name == "Deep Breath" || name == "DeepBreath" { return Entry(term: "Deep Breath", note: "This app") }
        return entries.first { Self.matches($0.term, name: name, bundleID: bundleID) }
    }

    static func matches(_ term: String, name: String, bundleID: String?) -> Bool {
        if term.contains("."), !term.contains(" ") {
            guard let b = bundleID else { return false }
            return b.lowercased().hasPrefix(term.lowercased())
        }
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: term) + "\\b"
        return name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.storeKey)
        }
    }
}
