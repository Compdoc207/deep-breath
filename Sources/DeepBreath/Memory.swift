import Foundation
import Darwin
import AppKit

enum Pressure: Int, Comparable {
    case normal = 0, elevated = 1, critical = 2

    /// kern.memorystatus_vm_pressure_level: 1 normal, 2 warning, 4 critical.
    init(sysctlLevel: Int32) {
        switch sysctlLevel {
        case 4: self = .critical
        case 2: self = .elevated
        default: self = .normal
        }
    }

    var label: String {
        switch self {
        case .normal: return "Normal"
        case .elevated: return "Elevated"
        case .critical: return "Critical"
        }
    }

    static func < (a: Pressure, b: Pressure) -> Bool { a.rawValue < b.rawValue }
}

struct MemorySnapshot {
    var used: UInt64        // app memory + wired + compressed
    var total: UInt64
    var swap: UInt64
    var pressure: Pressure
    var runningApps: Int
    var date = Date()

    static let empty = MemorySnapshot(used: 0, total: ProcessInfo.processInfo.physicalMemory, swap: 0, pressure: .normal, runningApps: 0)
}

/// Reads memory the way Activity Monitor does: "Memory Used" = app memory + wired + compressed.
enum MemoryReader {
    static func read() -> MemorySnapshot {
        MemorySnapshot(used: usedBytes(),
                       total: ProcessInfo.processInfo.physicalMemory,
                       swap: swapUsed(),
                       pressure: pressure(),
                       runningApps: regularAppCount())
    }

    static func usedBytes() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appMemory = internalPages > purgeable ? internalPages - purgeable : 0
        let wired = UInt64(stats.wire_count)
        let compressed = UInt64(stats.compressor_page_count)
        return (appMemory + wired + compressed) * page
    }

    static func swapUsed() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return usage.xsu_used
    }

    static func pressure() -> Pressure {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return Pressure(sysctlLevel: level)
    }

    static func regularAppCount() -> Int {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.count
    }
}

/// Each app's real footprint: the app's own process plus every helper process inside its bundle
/// (so Chrome, Edge and Electron apps are counted whole).
enum FootprintReader {
    static func footprint(pid: pid_t) -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return result == 0 ? info.ri_phys_footprint : nil
    }

    static func path(pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        return len > 0 ? String(cString: buf) : nil
    }

    /// - Parameter bundles: app pid → bundle path (e.g. "/Applications/Google Chrome.app").
    /// - Returns: app pid → total bytes.
    static func footprints(bundles: [pid_t: String]) -> [pid_t: UInt64] {
        let capacity = Int(proc_listallpids(nil, 0)) + 128
        var pids = [pid_t](repeating: 0, count: max(capacity, 256))
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var processes: [(pid_t, String)] = []
        for pid in pids.prefix(max(0, n)) where pid > 0 {
            if let p = path(pid: pid) { processes.append((pid, p)) }
        }
        var totals: [pid_t: UInt64] = [:]
        for (appPid, bundlePath) in bundles {
            let prefix = bundlePath.hasSuffix("/") ? bundlePath : bundlePath + "/"
            var sum: UInt64 = 0
            var sawOwn = false
            for (pid, p) in processes where p.hasPrefix(prefix) {
                sum += footprint(pid: pid) ?? 0
                if pid == appPid { sawOwn = true }
            }
            if !sawOwn { sum += footprint(pid: appPid) ?? 0 }
            totals[appPid] = sum
        }
        return totals
    }
}

/// Polls memory every 2 seconds and remembers how long the Mac has been at the current pressure level.
final class MemoryMonitor: ObservableObject {
    @Published private(set) var snapshot: MemorySnapshot = .empty
    @Published private(set) var pressureSince = Date()
    private var timer: Timer?

    init() {
        snapshot = MemoryReader.read()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        let s = MemoryReader.read()
        if s.pressure != snapshot.pressure { pressureSince = Date() }
        snapshot = s
    }
}

/// The clean score, 0 to 100. It drives the logo ring: red when the Mac is loaded, warming to green
/// as memory frees up. Phase 1 measures memory only: half from headroom (memory used out of 48 GB,
/// full marks at half used or less), half from pressure and swap (full marks: pressure normal, swap under 2 GB).
/// The Desktop and Downloads parts of the spec's score arrive with the sweep.
enum CleanScore {
    static func memory(_ s: MemorySnapshot, used: UInt64? = nil) -> Double {
        let u = s.total > 0 ? Double(used ?? s.used) / Double(s.total) : 0
        let headroom = max(0, min(100, (0.95 - u) / 0.45 * 100))

        var pressure: Double
        switch s.pressure {
        case .normal: pressure = 100
        case .elevated: pressure = 45
        case .critical: pressure = 10
        }
        let swapGB = Double(s.swap) / Fmt.gib
        if swapGB > 2 { pressure -= min(40, (swapGB - 2) * 8) }
        pressure = max(0, pressure)

        return (headroom + pressure) / 2
    }
}
