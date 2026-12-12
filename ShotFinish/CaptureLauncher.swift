import AppKit
import SwiftUI

struct CaptureLauncher: View {
    @ObservedObject var shortcut: GlobalShortcut
    @ObservedObject var capture: CaptureCoordinator
    let onCapture: () -> Void

    @FocusState private var captureFocused: Bool

    private static let graphite = Color(red: 32 / 255, green: 37 / 255, blue: 40 / 255)
    private static let lime = Color(red: 227 / 255, green: 248 / 255, blue: 89 / 255)

    var body: some View {
        VStack(spacing: 20) {
            captureCard
            shortcutCard
        }
        .padding(24)
        .frame(width: 504)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            shortcut.cancelRecording()
        }
        .onDisappear { shortcut.cancelRecording() }
    }

    private var captureCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Take a screenshot")
                        .font(.system(size: 24, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Select an area to edit, copy, or save.")
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .foregroundStyle(.white)

            Button(action: onCapture) {
                Label("Capture Area", systemImage: "viewfinder")
            }
            .buttonStyle(CaptureButtonStyle(background: Self.lime, foreground: Self.graphite,
                                           focused: captureFocused))
            .focused($captureFocused)
            .disabled(capture.isBusy)
        }
        .padding(24)
        .background(Self.graphite, in: RoundedRectangle(cornerRadius: 16))
    }

    private var shortcutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Keyboard shortcut", systemImage: "keyboard")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 8) {
                shortcutStatus
                Spacer(minLength: 8)
                Button("Restore Default") { shortcut.apply(.initial) }
                    .help("Restore Control–Shift–5")
                Button(shortcut.recording ? "Cancel" : "Record Shortcut") {
                    if shortcut.recording { shortcut.cancelRecording() } else { shortcut.record() }
                }
            }
            .controlSize(.large)

            if let message = shortcut.message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
                .strokeBorder(.primary.opacity(0.12))
        }
    }

    @ViewBuilder private var shortcutStatus: some View {
        if shortcut.recording {
            Text("Press a shortcut…").foregroundStyle(.secondary)
        } else if let active = shortcut.active {
            Text(active.label)
                .font(.system(.body, design: .monospaced, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
        } else {
            Text("Unavailable").foregroundStyle(.secondary)
        }
    }
}

private struct CaptureButtonStyle: ButtonStyle {
    let background: Color
    let foreground: Color
    let focused: Bool

    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        let feedback = configuration.isPressed ? Color.black.opacity(0.12) : Color.white.opacity(0.16)

        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(foreground)
            .background {
                shape.fill(background).overlay {
                    if isEnabled && (configuration.isPressed || hovered) {
                        shape.fill(feedback)
                    }
                }
            }
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 12)
                        .inset(by: -4)
                        .strokeBorder(.white, lineWidth: 2)
                }
            }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.55)
            .onHover { hovered = $0 }
    }
}
