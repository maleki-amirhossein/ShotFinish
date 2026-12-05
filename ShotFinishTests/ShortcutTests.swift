import AppKit
import Carbon.HIToolbox
import Testing

@MainActor
struct ShortcutTests {
    @Test func conflictPreservesTheLastWorkingBindingAcrossRestart() throws {
        _ = NSApplication.shared
        let suite = "ShotFinishTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        // Reserve a combination for this test so the conflict does not depend on system shortcuts.
        let modifiers = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        let working = CaptureShortcut(key: UInt32(kVK_ANSI_J), modifiers: modifiers, label: "⌃⌥⇧⌘J")
        let busy = CaptureShortcut(key: UInt32(kVK_ANSI_K), modifiers: modifiers, label: "⌃⌥⇧⌘K")
        var reservation: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x54455354, id: 2)
        let status = RegisterEventHotKey(busy.key, modifiers, id, GetApplicationEventTarget(), 0, &reservation)
        try #require(status == noErr)
        defer { if let reservation { UnregisterEventHotKey(reservation) } }

        let original = GlobalShortcut(defaults: defaults)
        original.start {}
        defer { original.stop() }
        original.apply(working)
        try #require(original.active == working)
        original.apply(busy)
        #expect(original.message?.contains("unavailable") == true)
        #expect(original.active == working)
        original.stop()

        let restarted = GlobalShortcut(defaults: defaults)
        restarted.start {}
        defer { restarted.stop() }
        #expect(restarted.active == working)
    }
}
