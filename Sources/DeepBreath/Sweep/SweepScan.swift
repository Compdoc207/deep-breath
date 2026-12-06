import Foundation
import Darwin
import AppKit
import PDFKit

enum SweepPlace: String, Codable {
    case desktop, downloads

    var name: String { self == .desktop ? "Desktop" : "Downloads" }
}

/// One Desktop or Downloads item, with what the sweep knows about it.
struct SweepItem: Identifiable {
    let url: URL
    let place: SweepPlace
    let isFolder: Bool
    let size: UInt64
    let itemCount: Int
    let created: Date?
    let modified: Date?
    let whereFrom: [String]
    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

enum SweepFiles {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static var desktop: URL { home.appendingPathComponent("Desktop", isDirectory: true) }
    static var downloads: URL { home.appendingPathComponent("Downloads", isDirectory: true) }
    static var documents: URL { home.appendingPathComponent("Documents", isDirectory: true) }
    static var archive: URL { documents.appendingPathComponent("Archive", isDirectory: true) }

    /// Cloud-synced folders are never a filing home.
    static func isCloud(_ url: URL) -> Bool {
        let p = url.path
        return p.contains("/Library/Mobile Documents/") || p.contains("/Library/CloudStorage/")
            || p.contains("/Dropbox") || p.contains("/OneDrive") || p.contains("/Google Drive")
    }

    /// Desktop and Documents synced to iCloud Drive (shown before the first sweep).
    static var desktopInICloud: Bool {
        let values = try? desktop.resourceValues(forKeys: [.isUbiquitousItemKey])
        return values?.isUbiquitousItem ?? false
    }

    static func freeName(for url: URL, suffix: String) -> URL {
        let fm = FileManager.default
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        let dir = url.deletingLastPathComponent()
        var n = 1
        while true {
            let name = n == 1 ? "\(base) \(suffix)" : "\(base) \(suffix) \(n)"
            let candidate = dir.appendingPathComponent(ext.isEmpty ? name : "\(name).\(ext)")
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            n += 1
        }
    }

    static func todayStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// The web addresses macOS recorded a file was downloaded from.
    static func whereFrom(_ url: URL) -> [String] {
        let name = "com.apple.metadata:kMDItemWhereFroms"
        let size = getxattr(url.path, name, nil, 0, 0, 0)
        guard size > 0 else { return [] }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(url.path, name, $0.baseAddress, size, 0, 0) }
        guard read > 0,
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String]
        else { return [] }
        return list
    }

    /// Text from the first two pages of a PDF, read on the Mac only.
    static func pdfText(_ url: URL) -> String {
        guard url.pathExtension.lowercased() == "pdf",
              let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < 25_000_000,
              let doc = PDFDocument(url: url) else { return "" }
        var text = ""
        for i in 0..<min(2, doc.pageCount) { text += (doc.page(at: i)?.string ?? "") + " " }
        return String(text.prefix(6000))
    }
}

// MARK: - Safety: repos, AI folders and open files are never touched

enum SweepSafety {
    static let markers: Set<String> = [".git", "CLAUDE.md", "AGENTS.md", ".claude", ".cursor", ".venv", "venv",
                                       "node_modules", "package.json", "pyproject.toml", "requirements.txt", "conda-meta"]

    /// Paths that must not move: repos and AI folders, projects that Claude Code knows,
    /// and the current folder of every running process under the home folder.
    static func lockedPaths(scanning roots: [URL]) -> Set<String> {
        var locked = Set<String>()
        let fm = FileManager.default
        for root in roots {
            guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { continue }
            for item in items where (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                if let hit = findMarker(in: item, depth: 3) { locked.insert(hit.path) }
            }
        }
        locked.formUnion(claudeProjects())
        locked.formUnion(processFolders())
        return locked
    }

    /// The first folder at or below `folder` (up to `depth` levels) that holds a marker.
    private static func findMarker(in folder: URL, depth: Int) -> URL? {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return nil }
        if names.contains(where: { markers.contains($0) }) { return folder }
        guard depth > 0 else { return nil }
        for name in names where !name.hasPrefix(".") {
            let child = folder.appendingPathComponent(name)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: child.path, isDirectory: &isDir), isDir.boolValue,
               (try? child.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true,
               let hit = findMarker(in: child, depth: depth - 1) {
                return hit
            }
        }
        return nil
    }

    private static func claudeProjects() -> Set<String> {
        let url = SweepFiles.home.appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: url),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let projects = obj["projects"] as? [String: Any] else { return [] }
        return Set(projects.keys)
    }

    private static func processFolders() -> Set<String> {
        let home = SweepFiles.home.path
        var result = Set<String>()
        let capacity = Int(proc_listallpids(nil, 0)) + 128
        var pids = [pid_t](repeating: 0, count: max(capacity, 256))
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        for pid in pids.prefix(max(0, n)) where pid > 0 {
            var info = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { continue }
            let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { raw in
                String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
            }
            if path.hasPrefix(home + "/") { result.insert(path) }
        }
        return result
    }

    /// Files some app has open right now, under the given folders. They wait for the next sweep.
    static func openFiles(under roots: [URL]) -> Set<String> {
        let prefixes = roots.map { $0.path + "/" }
        var result = Set<String>()
        let capacity = Int(proc_listallpids(nil, 0)) + 128
        var pids = [pid_t](repeating: 0, count: max(capacity, 256))
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        let stride = MemoryLayout<proc_fdinfo>.stride
        for pid in pids.prefix(max(0, n)) where pid > 0 {
            let bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard bytes > 0 else { continue }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(bytes) / stride + 8)
            let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * stride))
            guard got > 0 else { continue }
            for fd in fds.prefix(Int(got) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
                var vinfo = vnode_fdinfowithpath()
                let vsize = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &vinfo, vsize) == vsize else { continue }
                let path = withUnsafeBytes(of: &vinfo.pvip.vip_path) { raw in
                    String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
                }
                if prefixes.contains(where: { path.hasPrefix($0) }) { result.insert(path) }
            }
        }
        return result
    }

    /// Locked: it is a locked path, sits inside one, or holds one.
    static func isLocked(_ url: URL, locked: Set<String>) -> Bool {
        let p = url.path
        return locked.contains { l in l == p || l.hasPrefix(p + "/") || p.hasPrefix(l + "/") }
    }
}

// MARK: - Scanning Desktop and Downloads

enum SweepScanner {
    static let inProgress: Set<String> = ["crdownload", "download", "part", "partial"]

    struct Result {
        var items: [SweepItem]
        var lockedCount: Int
        var waitingCount: Int   // open now, downloading, or downloaded in the last 24 hours
    }

    static func scan() -> Result {
        let fm = FileManager.default
        let roots = [SweepFiles.desktop, SweepFiles.downloads]
        let locked = SweepSafety.lockedPaths(scanning: roots)
        let open = SweepSafety.openFiles(under: roots)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isAliasFileKey, .isPackageKey,
                                      .fileSizeKey, .creationDateKey, .contentModificationDateKey, .addedToDirectoryDateKey]
        var items: [SweepItem] = []
        var lockedCount = 0, waiting = 0
        let dayAgo = Date().addingTimeInterval(-24 * 3600)

        for (place, root) in [(SweepPlace.desktop, SweepFiles.desktop), (.downloads, SweepFiles.downloads)] {
            guard let urls = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { continue }
            for url in urls {
                guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                // Links, aliases and workspace files stay put.
                if v.isSymbolicLink == true || v.isAliasFile == true || url.pathExtension == "code-workspace" { continue }
                if SweepSafety.isLocked(url, locked: locked) { lockedCount += 1; continue }
                if open.contains(url.path) || open.contains(where: { $0.hasPrefix(url.path + "/") }) { waiting += 1; continue }
                if place == .downloads {
                    if inProgress.contains(url.pathExtension.lowercased()) { waiting += 1; continue }
                    if let added = v.addedToDirectoryDate ?? v.creationDate, added > dayAgo { waiting += 1; continue }
                }
                let isFolder = v.isDirectory == true && v.isPackage != true
                var count = 0
                if isFolder { count = (try? fm.contentsOfDirectory(atPath: url.path).filter { !$0.hasPrefix(".") }.count) ?? 0 }
                items.append(SweepItem(url: url, place: place, isFolder: isFolder,
                                       size: UInt64(v.fileSize ?? 0), itemCount: count,
                                       created: v.creationDate, modified: v.contentModificationDate,
                                       whereFrom: SweepFiles.whereFrom(url)))
            }
        }
        items.sort { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
        return Result(items: items, lockedCount: lockedCount, waitingCount: waiting)
    }

    static func desktopCount() -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: SweepFiles.desktop.path).filter { !$0.hasPrefix(".") }.count) ?? 0
    }
}
