import AppKit
import ApplicationServices

enum TextOutput {
    private static let keyC: CGKeyCode = 8
    private static let keyV: CGKeyCode = 9

    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Fügt den Text in die aktive App ein (⌘V). Braucht Bedienungshilfen-Zugriff.
    static func paste() {
        sendKey(keyV, flags: .maskCommand)
    }

    /// Holt den markierten Text der aktiven App per ⌘C und stellt die Zwischenablage danach wieder her.
    static func captureSelection() async -> String? {
        guard hasAccessibility else { return nil }
        let pb = NSPasteboard.general
        let before = pb.changeCount
        let saved = pb.string(forType: .string)

        sendKey(keyC, flags: .maskCommand)
        try? await Task.sleep(nanoseconds: 200_000_000)

        guard pb.changeCount != before, let selected = pb.string(forType: .string) else { return nil }
        if let saved {
            pb.clearContents()
            pb.setString(saved, forType: .string)
        }
        let trimmed = selected.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : selected
    }

    private static func sendKey(_ key: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }
}
