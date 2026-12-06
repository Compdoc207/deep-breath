import Foundation
import AppKit

/// Remembers when each app was last in front, so a breath knows which apps are idle.
/// macOS does not keep this history, so tracking starts the first time Deep Breath runs.
final class ActivityTracker {
    static let shared = ActivityTracker()

    private let storeKey = "lastInFront.v1"
    private let startKey = "trackingStarted.v1"
    private var lastInFront: [String: Double]
    let trackingStarted: Date
    private var observers: [NSObjectProtocol] = []

    private init() {
        let d = UserDefaults.standard
        lastInFront = (d.dictionary(forKey: storeKey) as? [String: Double]) ?? [:]
        if let t = d.object(forKey: startKey) as? Double {
            trackingStarted = Date(timeIntervalSince1970: t)
        } else {
            trackingStarted = Date()
            d.set(trackingStarted.timeIntervalSince1970, forKey: startKey)
        }
    }

    func start() {
        guard observers.isEmpty else { return }
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.mark(app)
            })
        }
        if let front = NSWorkspace.shared.frontmostApplication { mark(front) }
    }

    static func key(for app: NSRunningApplication) -> String {
        app.bundleIdentifier ?? app.localizedName ?? "pid-\(app.processIdentifier)"
    }

    private func mark(_ app: NSRunningApplication) {
        lastInFront[Self.key(for: app)] = Date().timeIntervalSince1970
        UserDefaults.standard.set(lastInFront, forKey: storeKey)
    }

    /// When the app was last in front, as far as Deep Breath has seen. Nil = not seen in front since tracking began.
    func lastSeen(_ app: NSRunningApplication) -> Date? {
        if app.isActive { return Date() }
        return lastInFront[Self.key(for: app)].map { Date(timeIntervalSince1970: $0) }
    }
}
