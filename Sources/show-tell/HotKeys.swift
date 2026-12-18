import Carbon

private enum HotKey: UInt32 {
    case send = 1
    case cancel = 2
}

/// Escape and Option-Escape, held for the whole system while a show records. A Carbon hot key
/// takes the key before the app in front sees it, and needs no Accessibility grant.
final class HotKeys {
    private let onSend: () -> Void
    private let onCancel: () -> Void
    private var handler: EventHandlerRef?
    private var refs: [EventHotKeyRef] = []
    /// False when another app already holds a bare Escape: the pill then sends on a click.
    private(set) var holdsEscape = false

    init(onSend: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.onSend = onSend
        self.onCancel = onCancel
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let keys = Unmanaged<HotKeys>.fromOpaque(me!).takeUnretainedValue()
            HotKey(rawValue: id.id) == .send ? keys.onSend() : keys.onCancel()
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
        holdsEscape = register(.send, modifiers: 0)
        _ = register(.cancel, modifiers: UInt32(optionKey))
    }

    private func register(_ key: HotKey, modifiers: UInt32) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x5348_5754), id: key.rawValue) // "SHWT"
        guard RegisterEventHotKey(UInt32(kVK_Escape), modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr,
              let ref else { return false }
        refs.append(ref)
        return true
    }

    /// Gives Escape back to the other apps.
    func release() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}
