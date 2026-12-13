import Foundation
import JZCore
import JZDomain

/// 断点快照（FR-PLAY-012）：JSON 走 FileStore，原子写 + 备份由 JSONFileStore 负责。
public actor PlaybackSnapshotStore: PlaybackSnapshotStoring {
    public static let defaultPath = "Data/PlaybackSnapshot.json"

    private let files: any FileStore
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    public init(files: any FileStore, diagnostics: (any DiagnosticsPort)? = nil) {
        self.init(files: files, path: PlaybackSnapshotStore.defaultPath, diagnostics: diagnostics)
    }

    public init(files: any FileStore, path: String, diagnostics: (any DiagnosticsPort)? = nil) {
        self.files = files
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func load() async -> PlaybackSnapshot? {
        switch await store.load(PlaybackSnapshot.self, from: path) {
        case .loaded(let snapshot):
            return snapshot
        case .recoveredFromBackup(let snapshot):
            diagnostics?.record("snapshot-recovered-from-backup", level: .warning)
            return snapshot
        case .empty:
            return nil
        case .unrecoverable(let failure):
            diagnostics?.record("snapshot-unrecoverable:\(failure)", level: .error)
            return nil
        }
    }

    public func save(_ snapshot: PlaybackSnapshot) async {
        do {
            try await store.save(snapshot, to: path)
        } catch {
            diagnostics?.record("snapshot-save-failed:\(error)", level: .warning)
        }
    }

    public func clear() async {
        await removeFile(at: path, label: "snapshot-clear-failed")
        await removeFile(at: JSONFileStore.backupPath(for: path), label: "snapshot-backup-clear-failed")
    }

    private func removeFile(at target: String, label: String) async {
        do {
            try await files.remove(at: target)
        } catch AppFailure.fileMissing {
            return
        } catch {
            diagnostics?.record("\(label):\(error)", level: .warning)
        }
    }
}
