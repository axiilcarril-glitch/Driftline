import Carbon
import DriftlineCore

/// Global hotkeys via Carbon, which needs no Input Monitoring permission.
@MainActor
final class Hotkeys {
    fileprivate static var actions: [UInt32: @MainActor @Sendable () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    init(_ bindings: [(HotkeySpec, @MainActor @Sendable () -> Void)]) {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let key = id.id
            MainActor.assumeIsolated { Hotkeys.actions[key]?() }
            return noErr
        }, 1, &spec, nil, &handler)

        for (i, (hk, action)) in bindings.enumerated() {
            let id = UInt32(i + 1)
            Hotkeys.actions[id] = action
            var ref: EventHotKeyRef?
            RegisterEventHotKey(UInt32(hk.keyCode), 0, EventHotKeyID(signature: OSType(0x4452_4654), id: id),
                                GetApplicationEventTarget(), 0, &ref)
            if let ref { refs.append(ref) }
        }
    }

    func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        Hotkeys.actions.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}
