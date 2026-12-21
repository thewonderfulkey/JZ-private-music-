import Foundation
import JZCore

/// `PlaylistImportEngine` 的加载/一次性旧歌单迁移/保存/发布。
extension PlaylistImportEngine {
    // MARK: - 加载 / 一次性旧歌单迁移

    func loadIfNeeded() async {
        guard !loaded else { return }
        if loadTask == nil {
            loadTask = Task<Result<Void, AppFailure>, Never> { [weak self] in
                guard let self else { return .failure(.cancelled) }
                return await self.loadAndApply()
            }
        }
        if let loadTask { _ = await loadTask.value }
    }

    private func loadAndApply() async -> Result<Void, AppFailure> {
        let result = await loadFromDisk()
        switch result {
        case .success(let list):
            snapshots = list
            loadFailure = nil
        case .failure(let failure):
            snapshots = []
            loadFailure = failure
        }
        loaded = true
        publishSnapshots()
        return result.map { _ in () }
    }

    private func loadFromDisk() async -> Result<[ImportedPlaylist], AppFailure> {
        // 先看新文件是否存在：存在就绝不重导旧文件（Data 已存在不重导；坏文件也不回退旧源）。
        let newFileExists: Bool
        do {
            _ = try await files.read(at: path)
            newFileExists = true
        } catch let failure as AppFailure where failure == .fileMissing {
            newFileExists = false
        } catch let failure as AppFailure {
            return .failure(failure)
        } catch {
            return .failure(.unknown("playlist-read"))
        }

        if newFileExists {
            switch await store.load([ImportedPlaylist].self, from: path) {
            case .loaded(let list), .recoveredFromBackup(let list):
                return .success(normalized(list))
            case .empty:
                return .success([])
            case .unrecoverable(let failure):
                diagnostics?.record("playlist-store-unreadable:\(failure)", level: .error)
                return .failure(.unknown(ImportFailureCode.storeUnreadable))
            }
        }

        // 新文件不存在：尝试旧版 Documents/my_playlists.json 一次性迁移（只读旧、只写新）。
        do {
            guard let data = try await legacy.legacyPlaylistData() else { return .success([]) }
            let legacyList: [ImportedPlaylist]
            do {
                legacyList = try JSONDecoder().decode([ImportedPlaylist].self, from: data)
            } catch {
                diagnostics?.record("playlist-legacy-decode-failed", level: .warning)
                return .success([])
            }
            let migrated = normalized(legacyList)
            guard !migrated.isEmpty else { return .success([]) }
            do {
                try await store.save(migrated, to: path)
            } catch let failure as AppFailure {
                diagnostics?.record("playlist-legacy-save-failed:\(failure)", level: .error)
                return .failure(.unknown(ImportFailureCode.storeUnreadable))
            } catch {
                diagnostics?.record("playlist-legacy-save-failed", level: .error)
                return .failure(.unknown(ImportFailureCode.storeUnreadable))
            }
            diagnostics?.record("playlist-legacy-migrated:\(migrated.count)", level: .info)
            return .success(migrated)
        } catch let failure as AppFailure {
            diagnostics?.record("playlist-legacy-read-failed:\(failure)", level: .warning)
            return .success([])
        } catch {
            diagnostics?.record("playlist-legacy-read-failed", level: .warning)
            return .success([])
        }
    }

    /// 统一校验：只留四家在线平台；`importedAt` 归一化；曲目过滤/去重/截 1000；顺序不变。
    private func normalized(_ list: [ImportedPlaylist]) -> [ImportedPlaylist] {
        var out: [ImportedPlaylist] = []
        out.reserveCapacity(list.count)
        for raw in list {
            guard let platform = ImportRules.onlinePlatform(raw.platform) else {
                diagnostics?.record("playlist-dropped-platform:\(raw.platform)", level: .warning)
                continue
            }
            let sourceID = raw.sourceID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sourceID.isEmpty else {
                diagnostics?.record("playlist-dropped-source-id", level: .warning)
                continue
            }
            var copy = raw
            copy.platform = platform.rawValue
            copy.sourceID = sourceID
            copy.importedAt = ImportRules.normalizedImportedAt(raw.importedAt)
            copy.songs = ImportRules.normalizedTracks(raw.songs)
            if let cover = copy.cover, cover.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                copy.cover = nil
            }
            out.append(copy)
        }
        return out
    }

    // MARK: - 保存

    func commit(_ next: [ImportedPlaylist]) async -> Result<Void, AppFailure> {
        do {
            try await store.save(next, to: path)
        } catch let failure as AppFailure {
            diagnostics?.record("playlist-save-failed:\(failure)", level: .error)
            return .failure(failure)
        } catch {
            diagnostics?.record("playlist-save-failed", level: .error)
            return .failure(.unknown("playlist-save"))
        }
        snapshots = next
        publishSnapshots()
        return .success(())
    }
}
