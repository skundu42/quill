import AppKit
import ApplicationServices
import Foundation

enum TextInsertionError: LocalizedError {
    case accessibilityPermissionMissing
    case clipboardWriteFailed
    case targetUnavailableCopiedToClipboard

    var errorDescription: String? {
        switch self {
        case .accessibilityPermissionMissing: "Quill needs Accessibility access to type into other apps."
        case .clipboardWriteFailed: "Quill could not write the transcript to the clipboard."
        case .targetUnavailableCopiedToClipboard: "The original text field is no longer available. Your transcript was copied to the clipboard."
        }
    }
}

struct TextInsertionTarget {
    let processIdentifier: pid_t
    let appName: String
    let bundleIdentifier: String
    let focusedElement: AXUIElement?
    let pasteEventClassification: Task<Bool, Never>?

    init(
        processIdentifier: pid_t,
        focusedElement: AXUIElement?,
        pasteEventClassification: Task<Bool, Never>?,
        appName: String = "",
        bundleIdentifier: String = ""
    ) {
        self.processIdentifier = processIdentifier
        self.focusedElement = focusedElement
        self.pasteEventClassification = pasteEventClassification
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
    }

    func usesPasteEvent() async -> Bool {
        await pasteEventClassification?.value ?? false
    }

    func matches(processIdentifier: pid_t?, focusedElement: AXUIElement?) -> Bool {
        guard processIdentifier == self.processIdentifier,
              let originalElement = self.focusedElement,
              let focusedElement else { return false }
        return CFEqual(originalElement, focusedElement)
    }
}

@MainActor
protocol TextInsertionServing: AnyObject {
    func rememberFrontmostTarget()
    func captureTarget() -> TextInsertionTarget?
    func insert(_ text: String, mode: InsertionMode, target: TextInsertionTarget?) async throws
}

@MainActor
final class TextInsertionService: TextInsertionServing {
    private typealias PasteboardSnapshot = [[NSPasteboard.PasteboardType: Data]]

    private struct PendingClipboardRestoration {
        let generation: UUID
        let snapshot: PasteboardSnapshot
        let transcriptChangeCount: Int
    }

    private var lastExternalTarget: TextInsertionTarget?
    private var pendingClipboardRestoration: PendingClipboardRestoration?
    private var clipboardRestorationTask: Task<Void, Never>?

    func rememberFrontmostTarget() {
        _ = captureTarget()
    }

    func captureTarget() -> TextInsertionTarget? {
        guard let application = NSWorkspace.shared.frontmostApplication else { return nil }
        guard application.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return lastExternalTarget
        }

        let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
        var focusedValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )

        let focusedElement: AXUIElement?
        if status == .success,
           let focusedValue,
           CFGetTypeID(focusedValue) == AXUIElementGetTypeID() {
            focusedElement = (focusedValue as! AXUIElement)
        } else {
            focusedElement = nil
        }

        if let lastExternalTarget,
           lastExternalTarget.processIdentifier == application.processIdentifier,
           elementsAreEqual(lastExternalTarget.focusedElement, focusedElement) {
            return lastExternalTarget
        }

        let target = TextInsertionTarget(
            processIdentifier: application.processIdentifier,
            focusedElement: focusedElement,
            pasteEventClassification: focusedElement.map { element in
                Task.detached(priority: .userInitiated) {
                    Self.isInsideWebArea(element)
                }
            },
            appName: application.localizedName ?? "",
            bundleIdentifier: application.bundleIdentifier ?? ""
        )
        lastExternalTarget = target
        return target
    }

    func insert(_ text: String, mode: InsertionMode, target: TextInsertionTarget?) async throws {
        try Task.checkCancellation()
        guard !text.isEmpty else { return }

        if mode == .clipboard {
            try copyToClipboard(text)
            return
        }

        guard AXIsProcessTrusted() || CGPreflightPostEventAccess() else {
            throw TextInsertionError.accessibilityPermissionMissing
        }

        guard let target,
              let originalElement = target.focusedElement,
              target.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let application = NSRunningApplication(processIdentifier: target.processIdentifier),
              !application.isTerminated else {
            try copyToClipboard(text)
            throw TextInsertionError.targetUnavailableCopiedToClipboard
        }

        // Finish classification before restoring focus, then verify the original
        // element after the last suspension point and immediately before writing.
        let usesPasteEvent = await target.usesPasteEvent()
        try Task.checkCancellation()

        if !application.isActive {
            guard application.activate(options: []) else {
                try copyToClipboard(text)
                throw TextInsertionError.targetUnavailableCopiedToClipboard
            }
            try await Task.sleep(for: .milliseconds(150))
        }

        if !elementsAreEqual(currentFocusedElement(for: target.processIdentifier), originalElement) {
            guard AXUIElementSetAttributeValue(
                originalElement,
                kAXFocusedAttribute as CFString,
                kCFBooleanTrue
            ) == .success else {
                try copyToClipboard(text)
                throw TextInsertionError.targetUnavailableCopiedToClipboard
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        try Task.checkCancellation()
        guard hasFocus(target) else {
            try copyToClipboard(text)
            throw TextInsertionError.targetUnavailableCopiedToClipboard
        }

        // Native controls reliably support replacing the selected text through
        // Accessibility. Web editors need a real paste event so their input model
        // receives the corresponding DOM event. The target's path is classified
        // when dictation starts so insertion does not synchronously walk the AX tree.
        QuillLogger.insertion.info(
            "Insertion path: \(usesPasteEvent ? "paste event" : "accessibility", privacy: .public)"
        )
        if !usesPasteEvent,
           AXUIElementSetAttributeValue(
               originalElement,
               kAXSelectedTextAttribute as CFString,
               text as CFString
           ) == .success {
            return
        }
        try pasteWithClipboardPreservation(text, target: target)
    }

    private func hasFocus(_ target: TextInsertionTarget) -> Bool {
        let focusedElement = currentFocusedElement(for: target.processIdentifier)
        return target.matches(
            processIdentifier: NSWorkspace.shared.frontmostApplication?.processIdentifier,
            focusedElement: focusedElement
        )
    }

    private func currentFocusedElement(for processIdentifier: pid_t) -> AXUIElement? {
        let applicationElement = AXUIElementCreateApplication(processIdentifier)
        var focusedValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        ) == .success,
        let focusedValue,
        CFGetTypeID(focusedValue) == AXUIElementGetTypeID() else {
            return nil
        }
        return (focusedValue as! AXUIElement)
    }

    nonisolated private static func isInsideWebArea(_ element: AXUIElement) -> Bool {
        var current: AXUIElement? = element
        // Bound the walk in case an application exposes a malformed hierarchy.
        for _ in 0..<24 {
            guard let node = current else { return false }
            if stringAttribute(kAXRoleAttribute as CFString, from: node) == "AXWebArea" {
                return true
            }

            var parentValue: CFTypeRef?
            guard AXUIElementCopyAttributeValue(
                node,
                kAXParentAttribute as CFString,
                &parentValue
            ) == .success,
            let parentValue,
            CFGetTypeID(parentValue) == AXUIElementGetTypeID() else {
                return false
            }
            current = (parentValue as! AXUIElement)
        }
        return false
    }

    nonisolated private static func stringAttribute(_ attribute: CFString, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let value,
              CFGetTypeID(value) == CFStringGetTypeID() else {
            return nil
        }
        return value as? String
    }

    private func elementsAreEqual(_ lhs: AXUIElement?, _ rhs: AXUIElement?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case let (lhs?, rhs?): CFEqual(lhs, rhs)
        default: false
        }
    }

    private func copyToClipboard(_ text: String) throws {
        cancelPendingClipboardRestoration()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            throw TextInsertionError.clipboardWriteFailed
        }
    }

    private func pasteWithClipboardPreservation(_ text: String, target: TextInsertionTarget) throws {
        let pasteboard = NSPasteboard.general
        let snapshot: PasteboardSnapshot
        if let pendingClipboardRestoration,
           pasteboard.changeCount == pendingClipboardRestoration.transcriptChangeCount {
            snapshot = pendingClipboardRestoration.snapshot
        } else {
            snapshot = snapshotPasteboard(pasteboard)
        }
        cancelPendingClipboardRestoration()

        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            restorePasteboard(snapshot, to: pasteboard)
            throw TextInsertionError.clipboardWriteFailed
        }

        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) else {
            restorePasteboard(snapshot, to: pasteboard)
            try copyToClipboard(text)
            throw TextInsertionError.targetUnavailableCopiedToClipboard
        }
        keyDown.flags = .maskCommand
        // A command modifier on key-up makes some web editors treat both
        // events as paste commands. Clear it after the single command key-down.
        keyUp.flags = []
        // Reading rich clipboard contents can block. Recheck focus before posting
        // a paste event; if it changed, leave the transcript available to copy.
        guard hasFocus(target) else {
            throw TextInsertionError.targetUnavailableCopiedToClipboard
        }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        let transcriptChangeCount = pasteboard.changeCount
        let generation = UUID()
        pendingClipboardRestoration = PendingClipboardRestoration(
            generation: generation,
            snapshot: snapshot,
            transcriptChangeCount: transcriptChangeCount
        )
        clipboardRestorationTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(350))
            } catch {
                return
            }
            self?.restoreClipboardIfUnchanged(generation: generation)
        }
    }

    private func restoreClipboardIfUnchanged(generation: UUID) {
        guard let pendingClipboardRestoration,
              pendingClipboardRestoration.generation == generation else { return }

        let pasteboard = NSPasteboard.general
        if pasteboard.changeCount == pendingClipboardRestoration.transcriptChangeCount {
            restorePasteboard(pendingClipboardRestoration.snapshot, to: pasteboard)
        }
        self.pendingClipboardRestoration = nil
        clipboardRestorationTask = nil
    }

    private func cancelPendingClipboardRestoration() {
        clipboardRestorationTask?.cancel()
        clipboardRestorationTask = nil
        pendingClipboardRestoration = nil
    }

    private func snapshotPasteboard(_ pasteboard: NSPasteboard) -> PasteboardSnapshot {
        (pasteboard.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
                item.data(forType: type).map { (type, $0) }
            })
        }
    }

    private func restorePasteboard(_ snapshot: PasteboardSnapshot, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let items = snapshot.map { values -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in values { item.setData(data, forType: type) }
            return item
        }
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }
}
