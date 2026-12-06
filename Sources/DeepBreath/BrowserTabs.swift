import AppKit
import Foundation

// MARK: - Native messaging host

/// When Chrome or Edge starts Deep Breath's executable for the companion extension, it passes the
/// extension's origin as an argument. In that mode the app shows no window: it only relays messages
/// between the extension (stdin/stdout) and the running app (small files in Application Support).
enum NativeHost {
    static let name = "app.deepbreath.tabs"
    static let extensionID = "cbpdmmlphkopjcbolfpmgchgiljinbfn"

    static func shouldRun(_ args: [String]) -> Bool {
        args.dropFirst().contains { $0.hasPrefix("chrome-extension://") }
    }

    static var folder: URL {
        let url = LocalStore.folder.appendingPathComponent("Tabs", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func run() -> Never {
        let relay = HostRelay()
        relay.start()
        RunLoop.main.run()
        exit(0)
    }
}

private final class HostRelay {
    private var browser: String?
    private let output = FileHandle.standardOutput

    func start() {
        Thread.detachNewThread { [self] in readLoop() }
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [self] _ in pollCommands() }
    }

    private func readLoop() {
        let input = FileHandle.standardInput
        while true {
            let header = input.readData(ofLength: 4)
            guard header.count == 4 else { exit(0) }
            let length = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
            let body = input.readData(ofLength: length)
            guard body.count == length else { exit(0) }
            DispatchQueue.main.async { [self] in handle(body) }
        }
    }

    private func handle(_ data: Data) {
        guard var message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = message["type"] as? String else { return }
        if let b = message["browser"] as? String, b == "chrome" || b == "edge" { browser = b }
        guard let browser else { return }
        switch type {
        case "snapshot":
            message["receivedAt"] = Date().timeIntervalSince1970 * 1000
            write(message, to: "\(browser).json")
        case "closed":
            write(message, to: "\(browser)-result.json")
        default:
            break
        }
    }

    private func pollCommands() {
        guard let browser else { return }
        let url = NativeHost.folder.appendingPathComponent("\(browser)-command.json")
        guard let data = try? Data(contentsOf: url) else { return }
        try? FileManager.default.removeItem(at: url)
        var length = UInt32(data.count)
        var packet = Data(bytes: &length, count: 4)
        packet.append(data)
        output.write(packet)
    }

    private func write(_ object: [String: Any], to name: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        try? data.write(to: NativeHost.folder.appendingPathComponent(name), options: .atomic)
    }
}

// MARK: - Tabs, as the app sees them

enum Browser: String, CaseIterable, Identifiable {
    case chrome, edge
    var id: String { rawValue }

    var name: String { self == .chrome ? "Chrome" : "Edge" }
    var bundleID: String { self == .chrome ? "com.google.Chrome" : "com.microsoft.edgemac" }
    var extensionsPage: URL { URL(string: self == .chrome ? "chrome://extensions" : "edge://extensions")! }
    var hostsFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent(self == .chrome ? "Google/Chrome" : "Microsoft Edge")
            .appendingPathComponent("NativeMessagingHosts", isDirectory: true)
    }
    var isInstalledOnMac: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }
}

struct TabInfo: Decodable, Identifiable {
    let id: Int
    let windowId: Int
    let url: String
    let title: String
    let pinned: Bool
    let audible: Bool
    let incognito: Bool
    let active: Bool
    let lastSeen: Double   // ms since 1970

    var lastSeenDate: Date { Date(timeIntervalSince1970: lastSeen / 1000) }
    var host: String { URL(string: url)?.host ?? url }
}

struct TabSnapshot: Decodable {
    let browser: String
    let at: Double
    let receivedAt: Double?
    let tabs: [TabInfo]

    var windows: Int { Set(tabs.map(\.windowId)).count }
}

final class BrowserTabs: ObservableObject {
    @Published private(set) var snapshots: [Browser: TabSnapshot] = [:]
    /// A tab is stale when it has not been looked at for this many hours.
    @Published var staleHours: Int { didSet { UserDefaults.standard.set(staleHours, forKey: "tabs.staleHours") } }
    /// Tabs on these sites never close.
    @Published var keepSites: [String] { didSet { UserDefaults.standard.set(keepSites, forKey: "tabs.keepSites") } }

    static let staleChoices = [2, 4, 8, 12, 24, 48, 72]
    static let defaultKeepSites = ["claude.ai", "chatgpt.com", "grok.com", "vektortms.com", "repairdesk.co"]

    private var timer: Timer?

    init() {
        staleHours = UserDefaults.standard.object(forKey: "tabs.staleHours") as? Int ?? 12
        keepSites = UserDefaults.standard.stringArray(forKey: "tabs.keepSites") ?? Self.defaultKeepSites
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        var fresh: [Browser: TabSnapshot] = [:]
        for b in Browser.allCases {
            let url = NativeHost.folder.appendingPathComponent("\(b.rawValue).json")
            if let data = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(TabSnapshot.self, from: data) {
                fresh[b] = s
            }
        }
        snapshots = fresh
    }

    /// Connected: the extension has reported in the last 3 minutes.
    func isConnected(_ b: Browser) -> Bool {
        guard let s = snapshots[b] else { return false }
        let at = (s.receivedAt ?? s.at) / 1000
        return Date().timeIntervalSince1970 - at < 180
    }

    var connected: [Browser] { Browser.allCases.filter { isConnected($0) } }
    var totalTabs: Int { connected.reduce(0) { $0 + (snapshots[$1]?.tabs.count ?? 0) } }
    var totalWindows: Int { connected.reduce(0) { $0 + (snapshots[$1]?.windows ?? 0) } }

    func isKeptSite(_ url: String) -> Bool {
        guard let host = URL(string: url)?.host?.lowercased() else { return false }
        return keepSites.contains { site in
            let s = site.lowercased()
            return host == s || host.hasSuffix("." + s)
        }
    }

    /// Stale: not looked at for the stale time, and not pinned, playing sound, private or on a kept site.
    func staleTabs(_ b: Browser) -> [TabInfo] {
        guard isConnected(b), let s = snapshots[b] else { return [] }
        let cutoff = (Date().timeIntervalSince1970 - Double(staleHours) * 3600) * 1000
        return s.tabs
            .filter { !$0.pinned && !$0.audible && !$0.incognito && $0.lastSeen < cutoff && !isKeptSite($0.url) }
            .sorted { $0.lastSeen < $1.lastSeen }
    }

    /// Asks the extension to close these tabs. Returns tabs and windows closed, or nil if the browser did not answer.
    func close(_ b: Browser, tabIds: [Int]) async -> (tabs: Int, windows: Int)? {
        let requestId = UUID().uuidString
        let folder = NativeHost.folder
        let resultURL = folder.appendingPathComponent("\(b.rawValue)-result.json")
        try? FileManager.default.removeItem(at: resultURL)
        let command: [String: Any] = ["type": "close", "requestId": requestId, "tabIds": tabIds]
        guard let data = try? JSONSerialization.data(withJSONObject: command) else { return nil }
        try? data.write(to: folder.appendingPathComponent("\(b.rawValue)-command.json"), options: .atomic)

        for _ in 0..<60 {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if let d = try? Data(contentsOf: resultURL),
               let r = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
               r["requestId"] as? String == requestId {
                return ((r["closedTabs"] as? Int) ?? 0, (r["closedWindows"] as? Int) ?? 0)
            }
        }
        return nil
    }
}

// MARK: - Setup

enum BrowserSetup {
    static var extensionFolder: URL { LocalStore.folder.appendingPathComponent("Browser Extension", isDirectory: true) }

    static func manifestURL(_ b: Browser) -> URL { b.hostsFolder.appendingPathComponent("\(NativeHost.name).json") }
    static func isSetUp(_ b: Browser) -> Bool { FileManager.default.fileExists(atPath: manifestURL(b).path) }

    /// Copies the extension to Application Support, registers the helper with the browser,
    /// shows the folder in Finder and opens the browser's extensions page.
    @discardableResult
    static func setUp(_ b: Browser) -> String? {
        let fm = FileManager.default
        guard let source = ResourceLocator.url("BrowserExtension") else { return "The extension files are missing from the app." }
        do {
            if fm.fileExists(atPath: extensionFolder.path) { try fm.removeItem(at: extensionFolder) }
            try fm.copyItem(at: source, to: extensionFolder)
            try writeManifest(b)
        } catch {
            return "Setup did not finish: \(error.localizedDescription)"
        }
        NSWorkspace.shared.activateFileViewerSelecting([extensionFolder])
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.bundleID) {
            NSWorkspace.shared.open([b.extensionsPage], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        }
        return nil
    }

    static func writeManifest(_ b: Browser) throws {
        guard let exe = Bundle.main.executablePath else { return }
        try FileManager.default.createDirectory(at: b.hostsFolder, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "name": NativeHost.name,
            "description": "Deep Breath tab helper",
            "path": exe,
            "type": "stdio",
            "allowed_origins": ["chrome-extension://\(NativeHost.extensionID)/"],
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted])
        try data.write(to: manifestURL(b), options: .atomic)
    }

    /// Keeps the helper's path current if the app has moved (for example into Applications).
    static func refreshManifests() {
        for b in Browser.allCases where isSetUp(b) { try? writeManifest(b) }
    }
}
