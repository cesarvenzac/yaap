import Carbon.HIToolbox
import Foundation

/// A system-wide shortcut, through Carbon's hot keys: no Accessibility
/// permission needed, and the key press goes to Yaap only, never to the app
/// in front. ⌃⌥Y gives the panel focus (design/README.md, "Keys").
@MainActor
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let id: UInt32
    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1

    /// ⌃⌥Y: the panel's shortcut.
    static let focusPanel = (key: UInt32(kVK_ANSI_Y), modifiers: UInt32(controlKey | optionKey))

    /// Registers `key` with `modifiers` (Carbon's `controlKey`, `optionKey`…);
    /// nil if the system refused it, for example because another app holds it.
    init?(key: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        let id = Self.nextID
        Self.nextID += 1
        self.id = id
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKey = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            let id = hotKey.id
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKey.actions[id]?() } }
            return noErr
        }, 1, &spec, nil, &handler)
        guard installed == noErr else { return nil }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5941_4150), id: id) // "YAAP"
        guard RegisterEventHotKey(key, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref) == noErr, ref != nil else {
            if let handler { RemoveEventHandler(handler) }
            return nil
        }
        Self.actions[id] = action
    }

    /// Unregisters it: the key combination goes back to the other apps.
    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        ref = nil
        handler = nil
        Self.actions[id] = nil
    }
}
