import Foundation

enum FnGestureOutput: Equatable, Sendable {
    case startPushToTalk
    case stopDictation
    case lockHandsFree
    case cancelDictation
    case none
}

struct FnKeyGestureDetector: Sendable {
    let holdThreshold: TimeInterval
    let doubleTapWindow: TimeInterval

    private(set) var isFnPressed = false
    private(set) var isHandsFreeLocked = false

    private var fnDownTimestamp: TimeInterval?
    private var lastShortTapUpTimestamp: TimeInterval?
    private var otherKeyPressedDuringHold = false
    private var startedPushToTalkThisPress = false
    private var lockedHandsFreeThisPress = false

    init(
        holdThreshold: TimeInterval = 0.22,
        doubleTapWindow: TimeInterval = 0.35
    ) {
        self.holdThreshold = holdThreshold
        self.doubleTapWindow = doubleTapWindow
    }

    mutating func handleFnChanged(
        isPressed: Bool,
        mode: DictationMode,
        now: TimeInterval
    ) -> FnGestureOutput {
        guard isPressed != isFnPressed else { return .none }
        isFnPressed = isPressed

        if isPressed {
            fnDownTimestamp = now
            otherKeyPressedDuringHold = false
            startedPushToTalkThisPress = false
            lockedHandsFreeThisPress = false

            if isHandsFreeLocked {
                return .none
            }

            switch mode {
            case .pushToTalk:
                lastShortTapUpTimestamp = nil
                startedPushToTalkThisPress = true
                return .startPushToTalk

            case .hybrid:
                if let lastUp = lastShortTapUpTimestamp, now - lastUp <= doubleTapWindow {
                    lastShortTapUpTimestamp = nil
                    isHandsFreeLocked = true
                    lockedHandsFreeThisPress = true
                    return .lockHandsFree
                }
                startedPushToTalkThisPress = true
                return .startPushToTalk

            case .toggle:
                return .none
            }
        } else {
            let downTime = fnDownTimestamp
            let hadOtherKey = otherKeyPressedDuringHold
            let wasPushToTalk = startedPushToTalkThisPress
            let justLocked = lockedHandsFreeThisPress

            fnDownTimestamp = nil
            otherKeyPressedDuringHold = false
            startedPushToTalkThisPress = false
            lockedHandsFreeThisPress = false

            if hadOtherKey {
                return .none
            }

            if justLocked {
                return .none
            }

            if isHandsFreeLocked {
                isHandsFreeLocked = false
                lastShortTapUpTimestamp = nil
                return .stopDictation
            }

            switch mode {
            case .pushToTalk:
                lastShortTapUpTimestamp = nil
                return wasPushToTalk ? .stopDictation : .none

            case .hybrid:
                guard wasPushToTalk else { return .none }
                let elapsed = downTime.map { max(0, now - $0) } ?? 0
                if elapsed >= holdThreshold {
                    lastShortTapUpTimestamp = nil
                    return .stopDictation
                } else {
                    lastShortTapUpTimestamp = now
                    return .cancelDictation
                }

            case .toggle:
                isHandsFreeLocked = true
                return .lockHandsFree
            }
        }
    }

    mutating func handleOtherKeyDown() -> FnGestureOutput {
        guard isFnPressed else { return .none }
        otherKeyPressedDuringHold = true
        lastShortTapUpTimestamp = nil
        if startedPushToTalkThisPress {
            startedPushToTalkThisPress = false
            return .cancelDictation
        }
        return .none
    }

    mutating func reset() {
        isFnPressed = false
        isHandsFreeLocked = false
        fnDownTimestamp = nil
        lastShortTapUpTimestamp = nil
        otherKeyPressedDuringHold = false
        startedPushToTalkThisPress = false
        lockedHandsFreeThisPress = false
    }
}
