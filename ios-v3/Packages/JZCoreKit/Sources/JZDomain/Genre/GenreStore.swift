import Foundation
import JZCore

/// 曲风来源（优先级：用户手改/锁定 > 本地文件 GENRE > 外部补全）。
public enum GenreSource: String, Codable, Sendable, Equatable {
    case user
    case localFile
    case itunes
    case lastFM
}

/// 一首歌的曲风记录：GenreStore 的唯一真值，不复制到下载/收藏记录。
public struct GenreRecord: Codable, Equatable, Sendable {
    public var tags: [String]
    public var source: GenreSource
    public var locked: Bool
    public var checkedAt: Date?

    public init(tags: [String], source: GenreSource, locked: Bool = false,
                checkedAt: Date? = nil) {
        self.tags = tags
        self.source = source
        self.locked = locked
        self.checkedAt = checkedAt
    }
}

/// 曲风唯一仓库（T81）：受控词表 + 本地文件 GENRE + 用户手改/锁定 + 外部补全的单一真值源。
///
/// - 读取顺序：用户锁定/已有记录 → 本地文件内嵌 GENRE（离线）→ 未分类（`[]`）；
/// - 外部来源（iTunes/Last.fm）只允许在未锁定且当前为空时填入，不覆盖已有/锁定值；
/// - 归一化只走 `GenreVocabulary`（禁止在调用点另写一份映射或猜标签）。
public actor GenreStore {
    private let json: JSONFileStore
    private let path: String
    private let reader: (any TagReadingPort)?
    private let locator: (any LocalAudioLocating)?
    private let diagnostics: (any DiagnosticsPort)?
    private var records: [String: GenreRecord]?

    public init(files: any FileStore,
                reader: (any TagReadingPort)? = nil,
                locator: (any LocalAudioLocating)? = nil,
                path: String = GenrePolicies.storePath,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.json = JSONFileStore(files: files)
        self.path = path
        self.reader = reader
        self.locator = locator
        self.diagnostics = diagnostics
    }

    /// 一首歌的受控曲风；未知/无可靠来源返回 `[]`（展示层显示「未分类」）。
    public func genres(for track: TrackID) async -> [String] {
        if let record = await record(for: track) {
            if record.locked || !record.tags.isEmpty { return record.tags }
        }
        let localURL = await locator?.localURL(for: track)
        let localTags = await readLocalGenres(at: localURL)
        guard !localTags.isEmpty else { return await record(for: track)?.tags ?? [] }
        await put(GenreRecord(tags: localTags, source: .localFile, locked: false,
                              checkedAt: Date()), for: track)
        return localTags
    }

    public func record(for track: TrackID) async -> GenreRecord? {
        await loadAll()[track.key]
    }

    /// 用户手改：归一化后写入并锁定；归一化为空视为无效（不覆盖），返回实际保存的标签。
    @discardableResult
    public func setUserGenres(_ rawTags: [String], for track: TrackID) async -> [String] {
        let tags = GenreVocabulary.normalize(rawTags)
        guard !tags.isEmpty else { return await record(for: track)?.tags ?? [] }
        await put(GenreRecord(tags: tags, source: .user, locked: true, checkedAt: Date()), for: track)
        return tags
    }

    /// 恢复自动：解除锁定并删除记录（下次读取重新走本地 GENRE/外部）。
    public func clearUserLock(for track: TrackID) async {
        await remove(track)
    }

    /// 外部补全（iTunes / Last.fm）：只在未锁定且当前为空时填入；空结果只记 checkedAt，不覆盖。
    @discardableResult
    public func storeExternal(_ rawTags: [String], source: GenreSource, for track: TrackID) async -> Bool {
        guard source == .itunes || source == .lastFM else { return false }
        let tags = GenreVocabulary.normalize(rawTags)
        if let existing = await record(for: track), existing.locked || !existing.tags.isEmpty {
            return false
        }
        guard !tags.isEmpty else {
            await put(GenreRecord(tags: [], source: source, locked: false, checkedAt: Date()), for: track)
            return false
        }
        await put(GenreRecord(tags: tags, source: source, locked: false, checkedAt: Date()), for: track)
        return true
    }

    private func readLocalGenres(at url: URL?) async -> [String] {
        guard let url, let reader else { return [] }
        guard let facts = await reader.facts(atPath: url.path), let raw = facts.genre else { return [] }
        return GenreVocabulary.normalize([raw])
    }

    private func loadAll() async -> [String: GenreRecord] {
        if let records { return records }
        switch await json.load([String: GenreRecord].self, from: path) {
        case .loaded(let value), .recoveredFromBackup(let value):
            records = value
            return value
        case .empty:
            records = [:]
            return [:]
        case .unrecoverable(let failure):
            diagnostics?.record("genre-store-unreadable:\(failure)", level: .warning)
            records = [:]
            return [:]
        }
    }

    private func put(_ record: GenreRecord, for track: TrackID) async {
        var all = await loadAll()
        all[track.key] = record
        records = all
        await save(all)
    }

    private func remove(_ track: TrackID) async {
        var all = await loadAll()
        guard all.removeValue(forKey: track.key) != nil else { return }
        records = all
        await save(all)
    }

    private func save(_ all: [String: GenreRecord]) async {
        do {
            try await json.save(all, to: path)
        } catch {
            diagnostics?.record("genre-store-save-failed", level: .error)
        }
    }
}
