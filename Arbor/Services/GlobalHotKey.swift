import AppKit
import Carbon.HIToolbox
import ServiceManagement

/// Arbor's answer to Win+E: a system-wide shortcut that opens a new Arbor window from any app.
/// Uses Carbon's RegisterEventHotKey, which needs no Accessibility permission and works sandboxed.
enum HotKeyChoice: String, CaseIterable {
    case off, optionCommandE, controlOptionE, controlCommandE, optionCommandSpace

    var title: String {
        switch self {
        case .off: return String(localized: "Off")
        case .optionCommandE: return "⌥⌘E"
        case .controlOptionE: return "⌃⌥E"
        case .controlCommandE: return "⌃⌘E"
        case .optionCommandSpace: return String(localized: "⌥⌘Space")
        }
    }

    fileprivate var keyAndModifiers: (UInt32, UInt32)? {
        switch self {
        case .off: return nil
        case .optionCommandE: return (UInt32(kVK_ANSI_E), UInt32(optionKey | cmdKey))
        case .controlOptionE: return (UInt32(kVK_ANSI_E), UInt32(controlKey | optionKey))
        case .controlCommandE: return (UInt32(kVK_ANSI_E), UInt32(controlKey | cmdKey))
        case .optionCommandSpace: return (UInt32(kVK_Space), UInt32(optionKey | cmdKey))
        }
    }
}

final class GlobalHotKey {
    static let shared = GlobalHotKey()
    private static let signature = OSType(0x4152_4252)  // 'ARBR'
    private static let hotKeyID: UInt32 = 1

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var currentChoice: HotKeyChoice = .off
    var onPress: (() -> Void)?

    private init() {}

    /// Registers the shortcut chosen in Folder Options. Returns false if another app already owns it.
    @discardableResult
    func apply(_ choice: HotKeyChoice) -> Bool {
        if choice == currentChoice && (choice == .off || hotKey != nil) { return true }
        let previous = currentChoice
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        currentChoice = .off
        guard let (key, modifiers) = choice.keyAndModifiers else { return true }
        guard installHandlerIfNeeded() else {
            restore(previous)
            return false
        }
        let id = EventHotKeyID(signature: Self.signature, id: Self.hotKeyID)
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(key, modifiers, id, GetEventDispatcherTarget(), 0, &newRef)
        guard status == noErr, let newRef else {
            restore(previous)
            return false
        }
        hotKey = newRef
        currentChoice = choice
        return true
    }

    private func restore(_ previous: HotKeyChoice) {
        guard let (key, modifiers) = previous.keyAndModifiers, installHandlerIfNeeded() else { return }
        let id = EventHotKeyID(signature: Self.signature, id: Self.hotKeyID)
        var restored: EventHotKeyRef?
        if RegisterEventHotKey(key, modifiers, id, GetEventDispatcherTarget(), 0, &restored) == noErr, let restored {
            hotKey = restored
            currentChoice = previous
        }
    }

    private func installHandlerIfNeeded() -> Bool {
        if handler != nil { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var pressedID = EventHotKeyID()
            let paramStatus = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &pressedID
            )
            guard paramStatus == noErr,
                  pressedID.signature == GlobalHotKey.signature,
                  pressedID.id == GlobalHotKey.hotKeyID else {
                return OSStatus(eventNotHandledErr)
            }
            DispatchQueue.main.async { GlobalHotKey.shared.onPress?() }
            return noErr
        }, 1, &spec, nil, &handler)
        return status == noErr
    }
}

/// "Open Arbor at login", so the hotkey works right after you log in.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns an error message when macOS refuses (for example, the app isn't in /Applications).
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
