import AppKit
import Carbon
import SwiftUI
import XCTest
@testable import Quill

@MainActor
final class UIRegressionTests: XCTestCase {
    func testAccessibilityPressStartsShortcutRecording() throws {
        let button = ShortcutRecorderButton()
        button.shortcut = .defaultDictation
        var recorded: Quill.KeyboardShortcut?
        button.onRecord = { recorded = $0 }

        _ = button.accessibilityPerformPress()
        XCTAssertEqual(button.title, "Type shortcut…")
        button.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command, .option],
            timestamp: 0, windowNumber: 0, context: nil,
            characters: "d", charactersIgnoringModifiers: "d",
            isARepeat: false, keyCode: UInt16(kVK_ANSI_D)
        )))
        XCTAssertEqual(recorded, Quill.KeyboardShortcut(keyCode: UInt32(kVK_ANSI_D), modifiers: [.command, .option]))
        XCTAssertEqual(button.title, recorded?.title)

        button.isEnabled = false
        button.performClick(nil)
        XCTAssertEqual(button.title, recorded?.title)
    }

    func testEscapeCancelsShortcutRecordingWithoutOverwritingShortcut() throws {
        let button = ShortcutRecorderButton()
        button.shortcut = .defaultDictation
        var recorded: Quill.KeyboardShortcut?
        button.onRecord = { recorded = $0 }

        _ = button.accessibilityPerformPress()
        XCTAssertEqual(button.title, "Type shortcut…")
        button.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil,
            characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false, keyCode: UInt16(kVK_Escape)
        )))

        XCTAssertNil(recorded)
        XCTAssertEqual(button.title, Quill.KeyboardShortcut.defaultDictation.title)
    }

    func testIndicatorRemainsVisibleAfterAnImmediateRestart() async throws {
        let suite = "UIRegressionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let preferences = AppPreferences(defaults: defaults)
        let state = AppState.shared
        let previousPhase = state.phase
        defer {
            state.phase = previousPhase
            defaults.removePersistentDomain(forName: suite)
        }
        state.phase = .idle
        let existingWindows = Set(NSApp.windows.map(\.windowNumber))
        let controller = DictationPillPanelController(state: state, preferences: preferences)
        let panel = try XCTUnwrap(NSApp.windows.first {
            $0 is NSPanel && !existingWindows.contains($0.windowNumber)
        })
        defer { panel.orderOut(nil) }

        state.phase = .listening
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(panel.isVisible)
        state.phase = .idle
        try await Task.sleep(for: .milliseconds(20))
        state.phase = .listening
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(panel.isVisible)
        XCTAssertEqual(state.phase, .listening)
        withExtendedLifetime(controller) {}
    }

    func testDictationPillRespectsAllVisibilityModes() async throws {
        let suite = "UIRegressionTests.visibility.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let preferences = AppPreferences(defaults: defaults)
        let state = AppState.shared
        let previousPhase = state.phase
        defer {
            state.phase = previousPhase
            defaults.removePersistentDomain(forName: suite)
        }

        state.phase = .idle
        preferences.pillVisibility = .whileDictating
        let existingWindows = Set(NSApp.windows.map(\.windowNumber))
        let controller = DictationPillPanelController(state: state, preferences: preferences)
        let panel = try XCTUnwrap(NSApp.windows.first {
            $0 is NSPanel && !existingWindows.contains($0.windowNumber)
        })
        defer { panel.orderOut(nil) }

        // `.whileDictating` hides while idle and shows while active.
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(panel.isVisible)
        XCTAssertFalse(panel.isMovableByWindowBackground)

        state.phase = .listening
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(panel.isVisible)

        // `.hidden` keeps the panel hidden even during active dictation.
        preferences.pillVisibility = .hidden
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertFalse(panel.isVisible)

        // `.alwaysVisible` shows the panel even when idle.
        state.phase = .idle
        preferences.pillVisibility = .alwaysVisible
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(panel.isVisible)

        withExtendedLifetime(controller) {}
    }

    /// Regression test for GitHub Issue #3: the onboarding window must NOT enable
    /// `isMovableByWindowBackground`, which swallowed SwiftUI button clicks on macOS 14-27.
    func testIssue3OnboardingWindowDisablesMovableByWindowBackground() throws {
        let delegate = (NSApp.delegate as? AppDelegate) ?? AppDelegate()
        let previousOnboardingComplete = delegate.preferences.onboardingComplete
        defer {
            delegate.closePrimaryWindow()
            delegate.preferences.onboardingComplete = previousOnboardingComplete
        }

        delegate.preferences.onboardingComplete = false
        delegate.showPrimaryWindow()

        let onboardingWindow = try XCTUnwrap(
            NSApp.windows.first(where: { $0.title == "Welcome to Quill" })
        )
        XCTAssertFalse(
            onboardingWindow.isMovableByWindowBackground,
            "Issue #3 regression: onboarding window must not set isMovableByWindowBackground = true"
        )
        XCTAssertTrue(onboardingWindow.styleMask.contains(.titled))
        XCTAssertTrue(onboardingWindow.styleMask.contains(.closable))
    }

    func testOnboardingViewCanHostWithoutCrashing() {
        let suite = "UIRegressionTests.onboarding.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = AppPreferences(defaults: defaults)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("UIRegressionTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let modelManager = TinyASRModelManager(rootDirectory: tempDir)

        var completed = false
        let view = OnboardingView(controller: nil) {
            completed = true
        }
        .environmentObject(preferences)
        .environmentObject(AppState.shared)
        .environmentObject(modelManager)

        let hosting = NSHostingController(rootView: view)
        hosting.view.frame = NSRect(x: 0, y: 0, width: 680, height: 560)
        hosting.view.layoutSubtreeIfNeeded()

        XCTAssertFalse(completed)
        XCTAssertEqual(hosting.view.frame.width, 680)
        XCTAssertEqual(hosting.view.frame.height, 560)
    }
}
