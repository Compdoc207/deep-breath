import AppKit
import Carbon

extension Notification.Name {
    /// Start a breath from anywhere: the keyboard shortcut and the reminder pop-up post this.
    static let deepBreathStart = Notification.Name("DeepBreath.start")
}

/// Control-Option-B starts a breath from any app. Uses the system hot-key service,
/// which needs no Accessibility permission.
final class HotKey {
    static let shared = HotKey()
    static let label = "Control Option B"

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    func register() {
        guard hotKeyRef == nil else { return }
        if handlerRef == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .deepBreathStart, object: nil)
                }
                return noErr
            }, 1, &spec, nil, &handlerRef)
        }
        let id = EventHotKeyID(signature: OSType(0x4442_5254), id: 1) // "DBRT"
        RegisterEventHotKey(UInt32(kVK_ANSI_B), UInt32(controlKey | optionKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    func unregister() {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref) }
        hotKeyRef = nil
    }
}
