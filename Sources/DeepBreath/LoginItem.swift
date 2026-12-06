import ServiceManagement

/// Open Deep Breath at login, through macOS's own login items.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Returns a plain message if macOS refused.
    @discardableResult
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if on && needsApproval {
                return "Allow Deep Breath in System Settings, General, Login Items."
            }
            return nil
        } catch {
            return "macOS did not allow it: \(error.localizedDescription)"
        }
    }
}
