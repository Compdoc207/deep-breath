import SwiftUI
import AppKit

/// A look inside a folder without leaving the sweep: a one-line summary, its contents,
/// subfolders you can step into, and Show in Finder.
struct FolderPeek: View {
    let root: URL
    var maxHeight: CGFloat = 260

    @State private var trail: [URL] = []
    @State private var listing = FolderListing.empty
    @State private var loading = true

    private var current: URL { trail.last ?? root }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                crumb(root.lastPathComponent, depth: 0)
                ForEach(Array(trail.enumerated()), id: \.offset) { i, url in
                    Text("›").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    crumb(url.lastPathComponent, depth: i + 1)
                }
                Spacer(minLength: 8)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([current]) }
                    .buttonStyle(PaperButtonStyle(compact: true))
            }
            Text(loading ? "Looking inside…" : listing.summary)
                .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                .fixedSize(horizontal: false, vertical: true)
            if !loading && !listing.entries.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(listing.entries) { entry in
                            PeekRow(entry: entry) {
                                if entry.isFolder { trail.append(entry.url) }
                            }
                            Hairrule()
                        }
                        if listing.more > 0 {
                            Text("and \(listing.more) more").font(Typeface.body(12)).foregroundStyle(Paper.stone)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                        }
                    }
                }
                .frame(maxHeight: maxHeight)
                .hairlinePanel()
            }
        }
        .task(id: current) {
            loading = true
            let url = current
            listing = await Task.detached(priority: .userInitiated) { FolderListing.read(url) }.value
            loading = false
        }
    }

    private func crumb(_ name: String, depth: Int) -> some View {
        Button(name) { trail = Array(trail.prefix(depth)) }
            .buttonStyle(.plain)
            .font(Typeface.body(13, weight: depth == trail.count ? .semibold : .regular))
            .foregroundStyle(depth == trail.count ? Paper.ink : Paper.moss)
            .lineLimit(1)
            .disabled(depth == trail.count)
    }
}

struct PeekRow: View {
    let entry: FolderListing.Entry
    let onOpen: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                .resizable().frame(width: 16, height: 16)
            Text(entry.url.lastPathComponent).font(Typeface.body(13)).lineLimit(1).truncationMode(.middle)
            if entry.isFolder {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Paper.stone)
            }
            Spacer(minLength: 8)
            Text(entry.isFolder ? "\(entry.count) item\(entry.count == 1 ? "" : "s")" : Fmt.gbLabel(entry.size))
                .font(Typeface.mono(12)).foregroundStyle(Paper.stone)
            Text(entry.modified.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "")
                .font(Typeface.mono(12)).foregroundStyle(Paper.stone)
                .frame(width: 92, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background(hovering && entry.isFolder ? Paper.hover : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { onOpen() }
        .help(entry.isFolder ? "Look inside \(entry.url.lastPathComponent)" : entry.url.lastPathComponent)
    }
}

/// One folder's contents, folders first, with a plain summary of what kinds of files it holds.
struct FolderListing {
    struct Entry: Identifiable {
        let url: URL
        let isFolder: Bool
        let size: UInt64
        let modified: Date?
        let count: Int
        var id: String { url.path }
    }

    var entries: [Entry]
    var more: Int
    var summary: String

    static let empty = FolderListing(entries: [], more: 0, summary: "")
    static let limit = 300

    static func read(_ url: URL) -> FolderListing {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .fileSizeKey, .contentModificationDateKey]
        guard let urls = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return FolderListing(entries: [], more: 0, summary: "This folder could not be read.")
        }
        var entries: [Entry] = []
        var kinds: [String: Int] = [:]
        var total: UInt64 = 0
        var newest: Date?
        for u in urls {
            let v = try? u.resourceValues(forKeys: Set(keys))
            let isFolder = v?.isDirectory == true && v?.isPackage != true
            let size = UInt64(v?.fileSize ?? 0)
            let modified = v?.contentModificationDate
            var count = 0
            if isFolder { count = (try? fm.contentsOfDirectory(atPath: u.path).filter { !$0.hasPrefix(".") }.count) ?? 0 }
            entries.append(Entry(url: u, isFolder: isFolder, size: size, modified: modified, count: count))
            kinds[kind(of: u, isFolder: isFolder), default: 0] += 1
            total += size
            if let m = modified, m > (newest ?? .distantPast) { newest = m }
        }
        entries.sort {
            if $0.isFolder != $1.isFolder { return $0.isFolder }
            return $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
        }
        let more = max(0, entries.count - limit)
        if more > 0 { entries = Array(entries.prefix(limit)) }

        guard !urls.isEmpty else { return FolderListing(entries: [], more: 0, summary: "Empty.") }
        let parts = kinds.sorted { $0.value > $1.value }.prefix(5).map { "\($0.value) \(plural($0.key, $0.value))" }
        var summary = "\(urls.count) item\(urls.count == 1 ? "" : "s"): " + parts.joined(separator: ", ")
        if total > 0 { summary += " · \(Fmt.gbLabel(total)) of files" }
        if let newest { summary += " · newest \(newest.formatted(date: .abbreviated, time: .omitted))" }
        return FolderListing(entries: entries, more: more, summary: summary)
    }

    private static func kind(of url: URL, isFolder: Bool) -> String {
        if isFolder { return "folder" }
        switch url.pathExtension.lowercased() {
        case "pdf": return "PDF"
        case "png", "jpg", "jpeg", "heic", "gif", "tif", "tiff", "webp", "raw", "dng": return "image"
        case "mov", "mp4", "m4v", "avi": return "video"
        case "doc", "docx", "pages", "rtf", "txt", "md", "odt": return "document"
        case "xls", "xlsx", "numbers", "csv": return "spreadsheet"
        case "ppt", "pptx", "key": return "presentation"
        case "zip", "dmg", "pkg", "rar", "7z", "gz": return "archive or installer"
        case "mp3", "m4a", "wav", "aiff": return "audio file"
        case "app": return "app"
        default: return "other file"
        }
    }

    private static func plural(_ k: String, _ n: Int) -> String {
        guard n != 1 else { return k }
        switch k {
        case "PDF": return "PDFs"
        case "archive or installer": return "archives or installers"
        case "other file": return "other files"
        default: return k + "s"
        }
    }
}
