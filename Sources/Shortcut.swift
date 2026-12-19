import AppKit
import Carbon.HIToolbox

extension PanelShortcut {
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.intersection([.command, .control, .option]).isEmpty else { return nil }
        let keys: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: L("空格"), 51: "⌫", 71: "⌧", 76: "⌤", 117: "⌦",
            115: "↖", 116: "⇞", 119: "↘", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7",
            100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13",
            107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20"
        ]
        guard let label = keys[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased(),
              !label.isEmpty, !label.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        keyCode = UInt32(event.keyCode)
        keyLabel = label
        var bits: UInt32 = 0
        if flags.contains(.control) { bits |= UInt32(controlKey) }
        if flags.contains(.option) { bits |= UInt32(optionKey) }
        if flags.contains(.shift) { bits |= UInt32(shiftKey) }
        if flags.contains(.command) { bits |= UInt32(cmdKey) }
        modifiers = bits
    }

    var display: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + keyLabel
    }

    static func sameKeys(_ lhs: Self?, _ rhs: Self?) -> Bool {
        lhs?.keyCode == rhs?.keyCode && lhs?.modifiers == rhs?.modifiers
    }
}

@MainActor
final class ShortcutRegistration {
    private static let signature: OSType = 0x4E544348
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private var shortcut: PanelShortcut?
    private var activeEventID: UInt32 = 0
    private var nextEventID: UInt32 = 1
    var onPress: (() -> Void)?

    func apply(_ value: PanelShortcut?) -> Bool {
        if PanelShortcut.sameKeys(shortcut, value) { return true }
        guard let value else {
            removeRegistration()
            return true
        }
        guard installHandler() else { return false }
        let eventID = nextEventID
        nextEventID &+= 1
        var replacement: EventHotKeyRef?
        let result = RegisterEventHotKey(value.keyCode, value.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: eventID),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &replacement)
        guard result == noErr, let replacement else { return false }
        removeRegistration()
        registration = replacement
        shortcut = value
        activeEventID = eventID
        return true
    }

    func stop() {
        removeRegistration()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func removeRegistration() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        shortcut = nil
        activeEventID = 0
    }

    private func installHandler() -> Bool {
        if handler != nil { return true }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr else { return status }
            let owner = Unmanaged<ShortcutRegistration>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated { owner.press(identifier) }
        }, 1, &eventType, context, &handler)
        return result == noErr
    }

    private func press(_ identifier: EventHotKeyID) -> OSStatus {
        guard identifier.signature == Self.signature, identifier.id == activeEventID else {
            return OSStatus(eventNotHandledErr)
        }
        onPress?()
        return noErr
    }
}
