import SwiftUI

struct ExportHistoryView: View {
    @ObservedObject var history: ExportHistory
    @State private var selection: ExportHistory.Entry.ID?
    @State private var alert: HistoryAlert?
    @State private var feedback: String?
    @State private var transferring = false

    private enum HistoryAlert: Identifiable {
        case delete(ExportHistory.Entry)
        case clear
        case failure(String)

        var id: String {
            switch self {
            case .delete: "delete"
            case .clear: "clear"
            case .failure: "failure"
            }
        }
    }

    private var selected: ExportHistory.Entry? {
        history.entries.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Toggle("Keep Export History", isOn: Binding(
                    get: { history.isEnabled }, set: { history.setEnabled($0) }
                ))
                .toggleStyle(.switch)
                .accessibilityLabel("Keep Export History")
                Spacer()
                Text("Keeps the last \(ExportHistory.limit) PNG exports on this Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            if let warning = history.warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
            Divider()
            if history.entries.isEmpty {
                ContentUnavailableView(
                    "No Exports Yet", systemImage: "photo.on.rectangle",
                    description: Text(history.isEnabled
                        ? "Copy or save a PNG from the editor to see it here."
                        : "Turn on Keep Export History to collect the PNGs you copy or save.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    List(history.entries, selection: $selection) { entry in
                        HStack(spacing: 10) {
                            HistoryImage(history: history, entry: entry, previewSize: 88, thumbnail: true)
                                .frame(width: 44, height: 34)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.date, format: .dateTime.month(.abbreviated).day().year())
                                Text(entry.date, format: .dateTime.hour().minute().second())
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 3)
                        .tag(entry.id)
                    }
                    .listStyle(.sidebar)
                    .accessibilityLabel("Recent exports")
                    .frame(width: 230)
                    Divider()
                    if let selected {
                        HistoryImage(history: history, entry: selected, previewSize: 1600)
                            .id(selected.id)
                            .padding(24)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(nsColor: .underPageBackgroundColor))
                    }
                }
            }
            Divider()
            HStack(spacing: 10) {
                Button("Delete…") {
                    if let selected { alert = .delete(selected) }
                }
                .disabled(selected == nil || transferring)
                Button("Clear History…") { alert = .clear }
                    .disabled(history.entries.isEmpty || transferring)
                if let feedback {
                    Label(feedback, systemImage: "checkmark.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Save as PNG…", action: save)
                    .disabled(selected == nil || transferring)
                Button("Copy Image", action: copy)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("c", modifiers: .command)
                    .disabled(selected == nil || transferring)
            }
            .padding(16)
        }
        .frame(minWidth: 690, minHeight: 420)
        .onChange(of: history.entries, initial: true) {
            if selected == nil { selection = history.entries.first?.id }
        }
        .onChange(of: selection) { feedback = nil }
        .alert(item: $alert) { alert in
            switch alert {
            case .delete(let entry):
                Alert(title: Text("Delete this export?"),
                      message: Text("This removes the PNG from ShotFinish’s export history."),
                      primaryButton: .destructive(Text("Delete")) { history.delete(entry) },
                      secondaryButton: .cancel())
            case .clear:
                Alert(title: Text("Clear export history?"),
                      message: Text("This removes every PNG stored in ShotFinish’s export history."),
                      primaryButton: .destructive(Text("Clear History")) { history.clear() },
                      secondaryButton: .cancel())
            case .failure(let message):
                Alert(title: Text("Export History"), message: Text(message), dismissButton: .default(Text("OK")))
            }
        }
    }

    private func copy() {
        guard let selected else { return }
        transferring = true
        feedback = nil
        Task {
            defer { transferring = false }
            do {
                try PNGExport.copy(await history.data(for: selected), to: PNGExport.clipboard)
                feedback = "Image copied"
            } catch {
                alert = .failure("Couldn’t copy this PNG. Try again.")
            }
        }
    }

    private func save() {
        guard let selected, let window = NSApp.keyWindow, window.attachedSheet == nil else { return }
        let panel = PNGExport.savePanel(dated: selected.date)
        transferring = true
        feedback = nil
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else {
                transferring = false
                return
            }
            Task {
                defer { transferring = false }
                do {
                    try await history.save(selected, to: url)
                    feedback = "PNG saved"
                } catch {
                    alert = .failure("Couldn’t save this PNG. Check the destination and try again.")
                }
            }
        }
    }
}

private struct HistoryImage: View {
    let history: ExportHistory
    let entry: ExportHistory.Entry
    let previewSize: Int
    var thumbnail = false
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(image, scale: 1, label: Text("Exported PNG preview"))
                    .resizable()
                    .scaledToFit()
                    .accessibilityIdentifier("Exported PNG preview")
            } else if thumbnail {
                Image(systemName: "photo").foregroundStyle(.secondary)
            } else if failed {
                Label("Couldn’t load the preview.", systemImage: "exclamationmark.triangle")
            } else {
                ProgressView()
            }
        }
        .task(id: entry.id) {
            do {
                let result = try await history.preview(for: entry, maxDimension: previewSize)
                try Task.checkCancellation()
                image = result
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}
