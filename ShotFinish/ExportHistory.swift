import Combine
import Foundation
import ImageIO

@MainActor
final class ExportHistory: ObservableObject {
    struct Entry: Identifiable, Equatable, Sendable {
        let id: UUID
        let date: Date
    }

    nonisolated static let limit = 50
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var isEnabled: Bool
    @Published private(set) var warning: String?

    private let defaults: UserDefaults?
    private let files: ExportHistoryFiles
    private var generation = UUID()
    private var pendingUpdate: Task<Bool, Never>?
    private static let preference = "keepExportHistory"

    init(defaults: UserDefaults? = .standard, directory: URL) {
        self.defaults = defaults
        files = ExportHistoryFiles(directory: directory)
        isEnabled = defaults?.bool(forKey: Self.preference) ?? false
    }

    var recordingToken: UUID? { isEnabled ? generation : nil }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        generation = UUID()
        isEnabled = enabled
        defaults?.set(enabled, forKey: Self.preference)
    }

    func record(_ png: Data, token: UUID) async -> Bool {
        guard token == recordingToken else { return true }
        return await update(failure: "Couldn’t add the PNG to export history.") { files in
            try await files.add(png, limit: Self.limit)
        }.value
    }

    @discardableResult
    func refresh() -> Task<Bool, Never> {
        update(failure: "Couldn’t open export history. Reopen this window to try again.") { files in
            try await files.trim(to: Self.limit)
        }
    }

    @discardableResult
    func delete(_ entry: Entry) -> Task<Bool, Never> {
        update(failure: "Couldn’t delete this export. Try again.") { files in
            try await files.delete(entry)
        }
    }

    @discardableResult
    func clear() -> Task<Bool, Never> {
        // A clear also invalidates exports that started before the confirmation.
        generation = UUID()
        return update(failure: "Couldn’t clear export history. Try again.") { files in
            try await files.clear()
        }
    }

    func data(for entry: Entry) async throws -> Data {
        try await files.data(for: entry)
    }

    func save(_ entry: Entry, to url: URL) async throws {
        try await files.save(entry, to: url)
    }

    func preview(for entry: Entry, maxDimension: Int) async throws -> CGImage {
        try await files.preview(for: entry, maxDimension: maxDimension)
    }

    private func update(
        failure: String,
        _ operation: @escaping @Sendable (ExportHistoryFiles) async throws -> [Entry]
    ) -> Task<Bool, Never> {
        // Keep writes, clears, and their published results in the order they were requested.
        let previous = pendingUpdate
        let files = self.files
        let task = Task { [weak self] in
            _ = await previous?.value
            do {
                let entries = try await operation(files)
                self?.entries = entries
                self?.warning = nil
                return true
            } catch {
                if let entries = try? await files.list() { self?.entries = entries }
                self?.warning = failure
                return false
            }
        }
        pendingUpdate = task
        return task
    }
}

private actor ExportHistoryFiles {
    let directory: URL
    private let manager = FileManager.default

    init(directory: URL) {
        self.directory = directory
    }

    func list() throws -> [ExportHistory.Entry] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        do {
            let urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                      options: .skipsHiddenFiles)
            return try urls.compactMap { url -> ExportHistory.Entry? in
                guard url.pathExtension == "png", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent)
                else { return nil }
                let values = try url.resourceValues(forKeys: keys)
                guard values.isRegularFile == true, let date = values.contentModificationDate else { return nil }
                return .init(id: id, date: date)
            }.sorted {
                $0.date == $1.date ? $0.id.uuidString > $1.id.uuidString : $0.date > $1.date
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return []
        }
    }

    func add(_ png: Data, limit: Int) throws -> [ExportHistory.Entry] {
        try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        let existing = try list()
        let entry = ExportHistory.Entry(id: UUID(), date: Date())
        let destination = url(for: entry)
        try png.write(to: destination, options: .atomic)
        do {
            for older in existing.dropFirst(limit - 1) {
                try manager.removeItem(at: url(for: older))
            }
        } catch {
            try? manager.removeItem(at: destination)
            throw error
        }
        return [entry] + existing.prefix(limit - 1)
    }

    func trim(to limit: Int) throws -> [ExportHistory.Entry] {
        let entries = try list()
        for older in entries.dropFirst(limit) {
            try manager.removeItem(at: url(for: older))
        }
        return Array(entries.prefix(limit))
    }

    func delete(_ entry: ExportHistory.Entry) throws -> [ExportHistory.Entry] {
        do {
            try manager.removeItem(at: url(for: entry))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // An earlier export may already have evicted this entry.
        }
        return try list()
    }

    func clear() throws -> [ExportHistory.Entry] {
        do {
            try manager.removeItem(at: directory)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // A new history may never have created the directory.
        }
        return []
    }

    func data(for entry: ExportHistory.Entry) throws -> Data {
        try Data(contentsOf: url(for: entry))
    }

    func save(_ entry: ExportHistory.Entry, to destination: URL) throws {
        try data(for: entry).write(to: destination, options: .atomic)
    }

    func preview(for entry: ExportHistory.Entry, maxDimension: Int) throws -> CGImage {
        try Task.checkCancellation()
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(url(for: entry) as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw CocoaError(.fileReadCorruptFile) }
        return image
    }

    private func url(for entry: ExportHistory.Entry) -> URL {
        directory.appendingPathComponent(entry.id.uuidString).appendingPathExtension("png")
    }
}
