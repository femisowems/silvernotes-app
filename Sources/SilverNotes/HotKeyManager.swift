import AppKit
import Carbon

/// Global shortcuts via Carbon `RegisterEventHotKey`.
/// Chosen deliberately over an event tap: Carbon hotkeys need NO
/// Accessibility permission, so the user never sees a permission
/// prompt just to summon their notes (register §6.2).
///
/// v0.8.0 generalises the original single show/hide hotkey into the
/// capture family (see CaptureAction): every action registers its
/// own hotkey under its own id, all sharing one event handler. A
/// combo another app already owns fails its own registration only —
/// logged, never fatal: the sliver, menu-bar icon, and reopen still
/// summon the panel.
final class HotKeyManager {

    static let shared = HotKeyManager()

    var onAction: ((CaptureAction) -> Void)?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var handlerRef: EventHandlerRef?

    private init() {}

    /// (Re)registers every capture action's effective shortcut.
    /// Called at launch and whenever a Settings recorder pill changes
    /// a combo, so a new shortcut is live immediately.
    func registerAll() {
        installHandlerIfNeeded()
        for (_, ref) in hotKeyRefs { UnregisterEventHotKey(ref) }
        hotKeyRefs.removeAll()

        for action in CaptureAction.allCases {
            guard let shortcut = Preferences.captureShortcut(for: action) else { continue }
            let hotKeyID = EventHotKeyID(signature: OSType(0x534E5453), id: UInt32(action.rawValue)) // 'SNTS'
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref = ref {
                hotKeyRefs[hotKeyID.id] = ref
            } else {
                print("SilverNotes: hotkey registration failed for \(action.title) with OSStatus \(status) — \(ShortcutFormatter.string(for: shortcut)) may be taken by another app")
            }
        }
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let userData = userData, let event = event else { return OSStatus(eventNotHandledErr) }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &hotKeyID)
            guard status == noErr, let action = CaptureAction(rawValue: Int(hotKeyID.id)) else {
                return OSStatus(eventNotHandledErr)
            }
            manager.onAction?(action)
            return noErr
        }, 1, &eventType, selfPointer, &handlerRef)
    }

    func unregister() {
        for (_, ref) in hotKeyRefs { UnregisterEventHotKey(ref) }
        hotKeyRefs.removeAll()
        if let ref = handlerRef {
            RemoveEventHandler(ref)
            handlerRef = nil
        }
    }
}
