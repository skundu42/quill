import AppKit
import Carbon
import Foundation

enum GlobalHotkeyAction: Equatable {
    case press
    case release
    case toggle
    case pasteLast
    case ignore

    static func isEscapeCancellation(
        _ event: NSEvent,
        mode: DictationMode,
        dictationShortcut: KeyboardShortcut?
    ) -> Bool {
        guard event.keyCode == UInt16(kVK_Escape) else { return false }
        let modifiers = ShortcutModifiers(eventFlags: event.modifierFlags)
        return modifiers.isEmpty || (
            (mode == .pushToTalk || mode == .hybrid)
                && modifiers.isSubset(of: dictationShortcut?.modifiers ?? [])
        )
    }

    static func resolve(
        eventKind: UInt32,
        shortcutAction: GlobalShortcutAction = .dictation,
        mode: DictationMode
    ) -> GlobalHotkeyAction {
        if shortcutAction == .pasteLast {
            return eventKind == UInt32(kEventHotKeyPressed) ? .pasteLast : .ignore
        }

        switch mode {
        case .pushToTalk, .hybrid:
            if eventKind == UInt32(kEventHotKeyPressed) { return .press }
            if eventKind == UInt32(kEventHotKeyReleased) { return .release }
            return .ignore
        case .toggle:
            return eventKind == UInt32(kEventHotKeyPressed) ? .toggle : .ignore
        }
    }
}

enum GlobalHotkeyRegistrationError: LocalizedError, Equatable {
    case duplicate
    case unavailable(OSStatus)

    var errorDescription: String? {
        switch self {
        case .duplicate:
            "That shortcut is already assigned to another Quill action."
        case .unavailable:
            "That shortcut is already in use by macOS or another app."
        }
    }
}

@MainActor
protocol GlobalShortcutRegistering: AnyObject {
    func register(_ shortcut: KeyboardShortcut, for action: GlobalShortcutAction) throws
}

@MainActor
final class GlobalHotkeyManager: GlobalShortcutRegistering {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    var onToggle: (() -> Void)?
    var onLockHandsFree: (() -> Void)?
    var onPasteLast: (() -> Void)?
    var onEscape: (() -> Bool)?

    private struct Registration {
        let shortcut: KeyboardShortcut
        let reference: EventHotKeyRef
    }

    private var eventHandlerRef: EventHandlerRef?
    private var registrations: [GlobalShortcutAction: Registration] = [:]
    private var desiredDictationShortcut: KeyboardShortcut?
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    private var dictationTrigger: DictationTrigger = .fnKey
    private var dictationMode: DictationMode = .hybrid
    private var fnDetector = FnKeyGestureDetector()
    private var shortcutDetector = FnKeyGestureDetector()

    init() {
        installCarbonEventHandler()
        installEventMonitors()
    }

    deinit {
        for registration in registrations.values {
            UnregisterEventHotKey(registration.reference)
        }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
        if let globalEventMonitor { NSEvent.removeMonitor(globalEventMonitor) }
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
    }

    func setDictationTrigger(_ trigger: DictationTrigger) {
        guard dictationTrigger != trigger else { return }
        dictationTrigger = trigger
        fnDetector.reset()
        shortcutDetector.reset()

        switch trigger {
        case .fnKey:
            if let existing = registrations.removeValue(forKey: .dictation) {
                desiredDictationShortcut = existing.shortcut
                UnregisterEventHotKey(existing.reference)
            }
        case .customShortcut:
            if registrations[.dictation] == nil, let shortcut = desiredDictationShortcut {
                do {
                    registrations[.dictation] = try makeRegistration(shortcut, for: .dictation)
                } catch {
                    QuillLogger.app.error("Unable to activate custom dictation shortcut: \(error.localizedDescription)")
                }
            }
        }
    }

    func setDictationMode(_ mode: DictationMode) {
        dictationMode = mode
        fnDetector.reset()
        shortcutDetector.reset()
    }

    func resetGestureState() {
        fnDetector.reset()
        shortcutDetector.reset()
    }

    func register(_ shortcut: KeyboardShortcut, for action: GlobalShortcutAction) throws {
        guard shortcut.isValid else {
            throw GlobalHotkeyRegistrationError.unavailable(OSStatus(paramErr))
        }
        let otherAction: GlobalShortcutAction = action == .dictation ? .pasteLast : .dictation
        let otherShortcut = registrations[otherAction]?.shortcut
            ?? (otherAction == .dictation ? desiredDictationShortcut : nil)
        if otherShortcut == shortcut {
            throw GlobalHotkeyRegistrationError.duplicate
        }

        if action == .dictation && dictationTrigger == .fnKey {
            if desiredDictationShortcut == shortcut { return }
            // Verify availability with Carbon without holding the key grab while fn trigger is active.
            let probe = try makeRegistration(shortcut, for: .dictation)
            UnregisterEventHotKey(probe.reference)
            desiredDictationShortcut = shortcut
            return
        }

        if registrations[action]?.shortcut == shortcut { return }

        let previous = registrations.removeValue(forKey: action)
        if let previous { UnregisterEventHotKey(previous.reference) }

        do {
            let registration = try makeRegistration(shortcut, for: action)
            registrations[action] = registration
            if action == .dictation {
                desiredDictationShortcut = shortcut
            }
        } catch {
            if let previous {
                do {
                    registrations[action] = try makeRegistration(previous.shortcut, for: action)
                } catch {
                    QuillLogger.app.error("Unable to restore previous global hotkey: \(error.localizedDescription)")
                }
            }
            throw error
        }
    }

    private func makeRegistration(
        _ shortcut: KeyboardShortcut,
        for action: GlobalShortcutAction
    ) throws -> Registration {
        let signature = OSType(0x514C4C31) // QLL1
        let hotKeyID = EventHotKeyID(signature: signature, id: action.rawValue)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers.carbonValue,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )
        guard status == noErr, let reference else {
            QuillLogger.app.error("Unable to register global hotkey: \(status)")
            throw GlobalHotkeyRegistrationError.unavailable(status)
        }
        return Registration(shortcut: shortcut, reference: reference)
    }

    private func installCarbonEventHandler() {
        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]

        let handler: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            let kind = GetEventKind(event)
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, let action = GlobalShortcutAction(rawValue: hotKeyID.id) else {
                return OSStatus(eventNotHandledErr)
            }
            // Dispatch via DispatchQueue.main.async (never Task { @MainActor })
            // to avoid macOS 27 SerialExecutor.isMainExecutor crashes from Carbon callbacks.
            DispatchQueue.main.async {
                manager.handleHotkeyEvent(kind: kind, action: action)
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            handler,
            eventTypes.count,
            &eventTypes,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )
    }

    private func handleHotkeyEvent(kind: UInt32, action: GlobalShortcutAction) {
        if action == .pasteLast {
            if kind == UInt32(kEventHotKeyPressed) {
                onPasteLast?()
            }
            return
        }

        guard dictationTrigger == .customShortcut else { return }

        if dictationMode == .hybrid {
            let now = ProcessInfo.processInfo.systemUptime
            if kind == UInt32(kEventHotKeyPressed) {
                dispatchGestureOutput(shortcutDetector.handleFnChanged(isPressed: true, mode: .hybrid, now: now))
            } else if kind == UInt32(kEventHotKeyReleased) {
                dispatchGestureOutput(shortcutDetector.handleFnChanged(isPressed: false, mode: .hybrid, now: now))
            }
            return
        }

        switch GlobalHotkeyAction.resolve(eventKind: kind, shortcutAction: action, mode: dictationMode) {
        case .press: onPress?()
        case .release: onRelease?()
        case .toggle: onToggle?()
        case .pasteLast: onPasteLast?()
        case .ignore: break
        }
    }

    private func installEventMonitors() {
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]

        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            let eventType = event.type
            let keyCode = event.keyCode
            let modifierFlags = event.modifierFlags
            let timestamp = event.timestamp
            // Always bridge global monitor callbacks onto main queue via DispatchQueue.main.async.
            DispatchQueue.main.async {
                self?.handleMonitoredEvent(
                    type: eventType,
                    keyCode: keyCode,
                    modifierFlags: modifierFlags,
                    timestamp: timestamp,
                    rawEvent: event
                )
            }
        }

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown && event.keyCode == UInt16(kVK_Escape) {
                return self.handleEscape(event) ? nil : event
            }
            self.handleMonitoredEvent(
                type: event.type,
                keyCode: event.keyCode,
                modifierFlags: event.modifierFlags,
                timestamp: event.timestamp,
                rawEvent: event
            )
            return event
        }
    }

    private func handleMonitoredEvent(
        type: NSEvent.EventType,
        keyCode: UInt16,
        modifierFlags: NSEvent.ModifierFlags,
        timestamp: TimeInterval,
        rawEvent: NSEvent
    ) {
        if type == .keyDown {
            if keyCode == UInt16(kVK_Escape) {
                _ = handleEscape(rawEvent)
                return
            }
            if dictationTrigger == .fnKey, fnDetector.isFnPressed {
                dispatchGestureOutput(fnDetector.handleOtherKeyDown())
            }
            return
        }

        guard type == .flagsChanged, dictationTrigger == .fnKey else { return }

        let otherModifiers = modifierFlags.intersection([.command, .option, .control, .shift])
        let hasFunctionFlag = modifierFlags.contains(.function)

        if hasFunctionFlag && !otherModifiers.isEmpty {
            if fnDetector.isFnPressed {
                dispatchGestureOutput(fnDetector.handleOtherKeyDown())
            }
            return
        }

        let now = timestamp > 0 ? timestamp : ProcessInfo.processInfo.systemUptime
        let output = fnDetector.handleFnChanged(isPressed: hasFunctionFlag, mode: dictationMode, now: now)
        dispatchGestureOutput(output)
    }

    private func dispatchGestureOutput(_ output: FnGestureOutput) {
        switch output {
        case .startPushToTalk:
            onPress?()
        case .stopDictation:
            onRelease?()
        case .lockHandsFree:
            if let onLockHandsFree {
                onLockHandsFree()
            } else {
                onToggle?()
            }
        case .cancelDictation:
            _ = onEscape?()
        case .none:
            break
        }
    }

    private func handleEscape(_ event: NSEvent) -> Bool {
        guard GlobalHotkeyAction.isEscapeCancellation(
            event,
            mode: dictationMode,
            dictationShortcut: registrations[.dictation]?.shortcut ?? desiredDictationShortcut
        ) else { return false }
        let cancelled = onEscape?() ?? false
        if cancelled {
            resetGestureState()
        }
        return cancelled
    }
}

@MainActor
final class ShortcutCoordinator: ObservableObject {
    @Published private(set) var dictationShortcut: KeyboardShortcut
    @Published private(set) var pasteLastShortcut: KeyboardShortcut
    @Published private(set) var dictationError: String?
    @Published private(set) var pasteLastError: String?

    private let preferences: AppPreferences
    private let registrar: any GlobalShortcutRegistering

    init(preferences: AppPreferences, registrar: any GlobalShortcutRegistering) {
        self.preferences = preferences
        self.registrar = registrar
        dictationShortcut = preferences.dictationShortcut
        pasteLastShortcut = preferences.pasteLastShortcut
    }

    func start() {
        registerStored(dictationShortcut, for: .dictation)
        registerStored(pasteLastShortcut, for: .pasteLast)
    }

    func update(_ shortcut: KeyboardShortcut, for action: GlobalShortcutAction) {
        guard shortcut.isValid else {
            setError("Use a key together with Command, Option, Control, or Shift.", for: action)
            return
        }
        let otherShortcut = action == .dictation ? pasteLastShortcut : dictationShortcut
        guard shortcut != otherShortcut else {
            setError(GlobalHotkeyRegistrationError.duplicate.localizedDescription, for: action)
            return
        }

        do {
            try registrar.register(shortcut, for: action)
            switch action {
            case .dictation:
                dictationShortcut = shortcut
                preferences.dictationShortcut = shortcut
                dictationError = nil
            case .pasteLast:
                pasteLastShortcut = shortcut
                preferences.pasteLastShortcut = shortcut
                pasteLastError = nil
            }
        } catch {
            setError(error.localizedDescription, for: action)
        }
    }

    func error(for action: GlobalShortcutAction) -> String? {
        action == .dictation ? dictationError : pasteLastError
    }

    private func registerStored(_ shortcut: KeyboardShortcut, for action: GlobalShortcutAction) {
        do {
            try registrar.register(shortcut, for: action)
            setError(nil, for: action)
        } catch {
            setError(error.localizedDescription, for: action)
        }
    }

    private func setError(_ message: String?, for action: GlobalShortcutAction) {
        switch action {
        case .dictation: dictationError = message
        case .pasteLast: pasteLastError = message
        }
    }
}
