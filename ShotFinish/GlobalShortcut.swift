import Carbon.HIToolbox
import SwiftUI

struct CaptureShortcut: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32
    let label: String

    static let initial = CaptureShortcut(key: UInt32(kVK_ANSI_5),
                                         modifiers: UInt32(controlKey | shiftKey), label: "⌃⇧5")

    init(key: UInt32, modifiers: UInt32, label: String) {
        self.key = key
        self.modifiers = modifiers
        self.label = label
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.intersection([.control, .option, .command]).isEmpty,
              let character = event.characters(byApplyingModifiers: []),
              character.count == 1, character.allSatisfy({ $0.isLetter || $0.isNumber || $0.isPunctuation || $0.isSymbol || $0 == " " })
        else { return nil }
        var mask: UInt32 = 0
        var symbols = ""
        for (flag, value, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"),
                                      (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")] {
            if flags.contains(flag) {
                mask |= UInt32(value)
                symbols += symbol
            }
        }
        self.init(key: UInt32(event.keyCode), modifiers: mask,
                  label: symbols + (character == " " ? "Space" : character.uppercased()))
    }
}

@MainActor
final class GlobalShortcut: ObservableObject {
    @Published private(set) var active: CaptureShortcut?
    @Published private(set) var recording = false
    @Published private(set) var message: String?
    private let preference = "captureShortcut"
    private let defaults: UserDefaults
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private var monitor: Any?
    private var action: (() -> Void)?
    private var saved: CaptureShortcut = .initial

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func start(action: @escaping () -> Void) {
        self.action = action
        if let data = defaults.data(forKey: preference),
           let stored = try? JSONDecoder().decode(CaptureShortcut.self, from: data) {
            saved = stored
        }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == 0x53484F54, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated {
                let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
                if shortcut.active != nil { shortcut.action?() }
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            message = "Global shortcuts are unavailable. Use Capture Area in the menu bar."
            return
        }
        apply(saved)
    }

    private func unregister() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        active = nil
    }

    private func register(_ shortcut: CaptureShortcut) -> Bool {
        let id = EventHotKeyID(signature: 0x53484F54, id: 1)
        guard handler != nil,
              RegisterEventHotKey(shortcut.key, shortcut.modifiers, id, GetApplicationEventTarget(),
                                  0, &registration) == noErr else { return false }
        active = shortcut
        return true
    }

    func apply(_ shortcut: CaptureShortcut) {
        endRecording()
        unregister()
        guard register(shortcut) else {
            if shortcut != saved { _ = register(saved) }
            message = "\(shortcut.label) is unavailable. Choose another shortcut or use Capture Area in the menu bar."
            return
        }
        saved = shortcut
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: preference)
        message = nil
    }

    func record() {
        guard !recording else { return }
        unregister()
        recording = true
        message = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == kVK_Escape {
                cancelRecording()
            } else if let shortcut = CaptureShortcut(event: event) {
                apply(shortcut)
            } else {
                message = "Include Control, Option, or Command with a printable key."
            }
            return nil
        }
    }

    func cancelRecording() {
        if recording { apply(saved) }
    }

    private func endRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    func stop() {
        endRecording()
        unregister()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}

struct ShortcutSettings: View {
    @ObservedObject var shortcut: GlobalShortcut

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Capture Area shortcut").font(.headline)
            HStack {
                Text(shortcut.recording ? "Press a shortcut…" : shortcut.active?.label ?? "Unavailable")
                Spacer()
                Button(shortcut.recording ? "Cancel" : "Record Shortcut") {
                    if shortcut.recording { shortcut.cancelRecording() } else { shortcut.record() }
                }
            }
            if let message = shortcut.message {
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
            Button("Restore Default (⌃⇧5)") { shortcut.apply(.initial) }
        }
        .frame(width: 320)
        .padding(22)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            shortcut.cancelRecording()
        }
        .onDisappear { shortcut.cancelRecording() }
    }
}
