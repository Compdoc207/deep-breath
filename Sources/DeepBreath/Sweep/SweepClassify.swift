import Foundation

/// A suggested place for one item, with the reason shown on its card.
struct SweepSuggestion {
    var choice: SweepChoice
    var subfolder: String?
    var reason: String
    /// Strong enough for a later, fast run to file it without asking.
    var strong: Bool
    /// Tokens a rule could be made from: the matched word, or the file kind and source.
    var ruleToken: String
}

enum SweepText {
    /// Lower case, separators to spaces, letters and digits split: "TRAYE_BOL123.pdf" → "traye bol 123 pdf".
    static func normalise(_ s: String) -> String {
        var t = s.lowercased()
        for ch in ["_", "-", ".", "(", ")", "[", "]", ","] { t = t.replacingOccurrences(of: ch, with: " ") }
        t = t.replacingOccurrences(of: "([a-z])([0-9])", with: "$1 $2", options: .regularExpression)
        t = t.replacingOccurrences(of: "([0-9])([a-z])", with: "$1 $2", options: .regularExpression)
        return " " + t.split(separator: " ").joined(separator: " ") + " "
    }

    static func hits(_ keywords: [String], in text: String) -> [String] {
        keywords.filter { text.contains(" " + $0 + " ") }
    }

    /// Words of four letters or more, for matching a file to a subfolder.
    static func stems(_ s: String) -> Set<String> {
        Set(normalise(s).split(separator: " ").filter { $0.count >= 4 }.map { String($0.prefix(5)) })
    }
}

enum SweepClassifier {
    static func suggest(_ item: SweepItem, businesses: [Business], rules: [SweepRule]) -> SweepSuggestion {
        let name = SweepText.normalise(item.url.deletingPathExtension().lastPathComponent)
        let ext = item.isFolder ? "folder" : item.url.pathExtension.lowercased()
        let host = item.whereFrom.compactMap { URL(string: $0)?.host?.lowercased() }.first
        let kindToken = "kind:\(ext)" + (host.map { "|from:\($0)" } ?? "")

        // 1. Kev's rules always win.
        for rule in rules {
            if rule.token.hasPrefix("word:"), name.contains(" " + rule.token.dropFirst(5) + " ") {
                return SweepSuggestion(choice: rule.choice, subfolder: rule.subfolder,
                                       reason: "Your rule for files named with \u{201C}\(rule.token.dropFirst(5))\u{201D}",
                                       strong: true, ruleToken: rule.token)
            }
            if rule.token == kindToken {
                return SweepSuggestion(choice: rule.choice, subfolder: rule.subfolder,
                                       reason: "Your rule for \(ext.uppercased()) files" + (host.map { " from \($0)" } ?? ""),
                                       strong: true, ruleToken: rule.token)
            }
        }

        // 2. Old screenshots and leftover installers.
        let lowerName = item.name.lowercased()
        if (lowerName.hasPrefix("screenshot") || lowerName.hasPrefix("screen shot")),
           let made = item.created, made < Date().addingTimeInterval(-30 * 24 * 3600) {
            return SweepSuggestion(choice: .archive, subfolder: "Screenshots",
                                   reason: "A screenshot more than 30 days old", strong: false, ruleToken: kindToken)
        }
        if ["dmg", "pkg"].contains(ext) {
            return SweepSuggestion(choice: .trash, subfolder: nil,
                                   reason: "An installer; the app is most likely installed already", strong: false, ruleToken: kindToken)
        }

        // 3. Name, download source and PDF text, scored per business.
        let source = SweepText.normalise(item.whereFrom.joined(separator: " "))
        let pdf = item.isFolder ? "" : SweepText.normalise(SweepFiles.pdfText(item.url))
        // A folder is also judged by the names of what is inside it.
        let inside = item.isFolder ? SweepText.normalise(insideNames(item.url).joined(separator: " ")) : ""
        var best: (index: Int, score: Int, reason: String, word: String?, nameHit: Bool)?
        for (i, b) in businesses.enumerated() {
            let n = SweepText.hits(b.keywords, in: name)
            let s = SweepText.hits(b.keywords, in: source)
            let p = SweepText.hits(b.keywords, in: pdf)
            let f = SweepText.hits(b.keywords, in: inside)
            let score = n.count * 5 + s.count * 3 + min(p.count, 4) * 2 + min(f.count, 3) * 2
            guard score > 0 else { continue }
            var reason: String
            if let w = n.first { reason = "The name says \u{201C}\(w)\u{201D}" }
            else if let w = s.first { reason = "Downloaded from an address with \u{201C}\(w)\u{201D}" }
            else if let w = f.first { reason = "Files inside are named with \u{201C}\(w)\u{201D}" }
            else { reason = "The PDF mentions \u{201C}\(p.first ?? "")\u{201D}" }
            if best == nil || score > best!.score {
                best = (i, score, reason, n.first ?? s.first ?? f.first ?? p.first, !n.isEmpty)
            }
        }
        if let best {
            let sub = subfolder(for: item, word: best.word, home: businesses[best.index].home)
            return SweepSuggestion(choice: .business(best.index), subfolder: sub,
                                   reason: best.reason + (sub.map { ", so \($0)" } ?? ""),
                                   strong: best.nameHit || best.score >= 6,
                                   ruleToken: best.word.map { "word:\($0)" } ?? kindToken)
        }

        return SweepSuggestion(choice: .leave, subfolder: nil,
                               reason: "No clear signal yet; your choice teaches it", strong: false, ruleToken: kindToken)
    }

    /// Names of up to 200 items inside a folder, two levels deep.
    static func insideNames(_ folder: URL) -> [String] {
        let fm = FileManager.default
        var names: [String] = []
        guard let e = fm.enumerator(at: folder, includingPropertiesForKeys: nil,
                                    options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        for case let url as URL in e {
            if e.level > 2 { e.skipDescendants(); continue }
            names.append(url.deletingPathExtension().lastPathComponent)
            if names.count >= 200 { break }
        }
        return names
    }

    /// The home's subfolder that best fits the item, by shared words.
    static func subfolder(for item: SweepItem, word: String?, home: String?) -> String? {
        guard let home else { return nil }
        let itemStems = SweepText.stems(item.name).union(word.map { SweepText.stems($0) } ?? [])
        guard !itemStems.isEmpty else { return nil }
        var best: (String, Int)?
        for sub in subfolders(of: home) {
            let overlap = SweepText.stems(sub).intersection(itemStems).count
            if overlap > 0 && overlap > (best?.1 ?? 0) { best = (sub, overlap) }
        }
        return best?.0
    }

    static func subfolders(of home: String) -> [String] {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: home)) ?? []
        return names.filter { name in
            var isDir: ObjCBool = false
            return !name.hasPrefix(".") && fm.fileExists(atPath: (home as NSString).appendingPathComponent(name), isDirectory: &isDir) && isDir.boolValue
        }.sorted()
    }
}

// MARK: - Homes: the folders Kev already has

struct HomeCandidate: Identifiable {
    let path: String
    let score: Int
    let reason: String
    let samples: [String]
    let fileCount: Int
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
    var shortPath: String { path.replacingOccurrences(of: SweepFiles.home.path, with: "~") }
}

enum HomeSurvey {
    /// The top three existing folders for each business, from the Desktop and Documents, four levels deep.
    static func candidates(businesses: [Business], locked: Set<String>) -> [[HomeCandidate]] {
        var folders: [(path: String, names: String, files: [String])] = []
        let fm = FileManager.default
        func walk(_ url: URL, depth: Int, parents: String) {
            guard depth > 0, folders.count < 3000,
                  let kids = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])
            else { return }
            for kid in kids {
                guard let v = try? kid.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
                      v.isDirectory == true, v.isPackage != true,
                      !SweepFiles.isCloud(kid), !SweepSafety.isLocked(kid, locked: locked) else { continue }
                let files = ((try? fm.contentsOfDirectory(atPath: kid.path)) ?? []).filter { !$0.hasPrefix(".") }
                folders.append((kid.path, parents + " " + kid.lastPathComponent, Array(files.prefix(40))))
                walk(kid, depth: depth - 1, parents: parents + " " + kid.lastPathComponent)
            }
        }
        walk(SweepFiles.desktop, depth: 4, parents: "")
        walk(SweepFiles.documents, depth: 4, parents: "")

        return businesses.map { b in
            var scored: [HomeCandidate] = []
            for f in folders {
                let own = SweepText.normalise((f.path as NSString).lastPathComponent)
                let parents = SweepText.normalise(f.names)
                let ownHits = SweepText.hits(b.keywords, in: own) + (own.contains(SweepText.normalise(b.name)) ? [b.name.lowercased()] : [])
                let parentHits = SweepText.hits(b.keywords, in: parents)
                let fileHits = f.files.filter { !SweepText.hits(b.keywords, in: SweepText.normalise($0)).isEmpty }
                let score = ownHits.count * 10 + parentHits.count * 2 + fileHits.count
                guard score >= 3 else { continue }
                var reason = ""
                if let w = ownHits.first { reason = "The folder name says \u{201C}\(w)\u{201D}" }
                else if let w = parentHits.first { reason = "It sits inside a folder about \u{201C}\(w)\u{201D}" }
                if !fileHits.isEmpty {
                    reason += (reason.isEmpty ? "" : "; ") + "\(fileHits.count) of \(f.files.count) files point to \(b.name)"
                }
                scored.append(HomeCandidate(path: f.path, score: score, reason: reason,
                                            samples: Array(f.files.prefix(4)), fileCount: f.files.count))
            }
            return Array(scored.sorted { $0.score > $1.score }.prefix(3))
        }
    }
}
