import Foundation
import JZCore

/// 曲风来源（优先级：用户手改/锁定 > 本地文件 GENRE > 外部补全）。
public enum GenreSource: String, Codable, Sendable, Equatable {
    case user
    case localFile
    case itunes
    case lastFM
    case qq
    case kugou
    case netease

    /// 外部只读补全来源（允许 storeExternal 写入）。
    public var isExternal: Bool {
        switch self {
        case .itunes, .lastFM, .qq, .kugou, .netease: return true
        case .user, .localFile: return false
        }
    }
}

/// 一首歌的曲风记录：GenreStore 的唯一真值，不复制到下载/收藏记录。
public struct GenreRecord: Codable, Equatable, Sendable {
    public var tags: [String]
    public var source: GenreSource
    public var locked: Bool
    public var checkedAt: Date?
    /// 最近一次外部补全检查（成功/空结果），用于 TTL 去重（T82）。
    public var externalCheckedAt: Date?
    /// 给已有本地标签补过标签的外部来源（T82；仅用于来源展示）。
    public var externalSource: GenreSource?
    /// 外部/本地可验证的发行年份（T82；用于年代标签与留档）。
    public var releaseYear: Int?
    /// T84：实际补过标签的外部来源集合（顺序=首次补入顺序；旧记录缺省回退 externalSource）。
    public var externalSources: [GenreSource]?

    public init(tags: [String], source: GenreSource, locked: Bool = false,
                checkedAt: Date? = nil, externalCheckedAt: Date? = nil,
                externalSource: GenreSource? = nil, releaseYear: Int? = nil,
                externalSources: [GenreSource]? = nil) {
        self.tags = tags
        self.source = source
        self.locked = locked
        self.checkedAt = checkedAt
        self.externalCheckedAt = externalCheckedAt
        self.externalSource = externalSource
        self.releaseYear = releaseYear
        self.externalSources = externalSources
    }
}

/// 曲风唯一仓库（T81/T82）：受控词表 + 本地文件 GENRE/年份 + 用户手改/锁定 + 外部补全的单一真值源。
///
/// - 读取顺序：用户锁定 → 本地文件标签（离线）→ 外部补全（仅按需、未锁定、可靠标签不足目标线且过 TTL）；
/// - 外部只能“补缺/加标签”，绝不删除已有标签、不覆盖用户锁定；
/// - 归一化只走 `GenreVocabulary`（禁止在调用点另写一份映射或猜标签）。
public actor GenreStore {
    private let json: JSONFileStore
    private let path: String
    private let reader: (any TagReadingPort)?
    private let locator: (any LocalAudioLocating)?
    private let diagnostics: (any DiagnosticsPort)?
    private let lookups: [any GenreLookupProviding]
    private let clock: @Sendable () -> Date
    private var records: [String: GenreRecord]?
    /// 同一会话内已尝试过外部补全的曲目（失败也不重复请求）。
    private var sessionAttempted: Set<String> = []

    public init(files: any FileStore,
                reader: (any TagReadingPort)? = nil,
                locator: (any LocalAudioLocating)? = nil,
                path: String = GenrePolicies.storePath,
                diagnostics: (any DiagnosticsPort)? = nil,
                lookups: [any GenreLookupProviding] = [],
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.json = JSONFileStore(files: files)
        self.path = path
        self.reader = reader
        self.locator = locator
        self.diagnostics = diagnostics
        self.lookups = lookups
        self.clock = now
    }

    /// 一首歌的受控标签；未知/无可靠来源返回 `[]`（展示层显示「未分类」）。
    /// 传入 `seed` 且标签不足目标线时才按需触发外部补全（不批量刷库）。
    public func genres(for track: TrackID, seed: GenreLookupSeed? = nil) async -> [String] {
        var record = await record(for: track)
        if record?.locked == true { return record?.tags ?? [] }
        if record?.tags.isEmpty ?? true {
            let local = await readLocalGenres(for: track)
            if !local.tags.isEmpty {
                var stored = record ?? GenreRecord(tags: [], source: .localFile, locked: false)
                stored.tags = local.tags
                stored.source = .localFile
                stored.checkedAt = clock()
                stored.releaseYear = local.year ?? stored.releaseYear
                await put(stored, for: track)
                record = stored
            }
        }
        if let seed, !lookups.isEmpty {
            let current = record?.tags ?? []
            if current.count < GenrePolicies.targetMinimumTags,
               shouldAttemptExternal(record) {
                record = await enrich(track: track, seed: seed, existing: record)
            }
        }
        return record?.tags ?? []
    }

    public func record(for track: TrackID) async -> GenreRecord? {
        await loadAll()[track.key]
    }

    /// 用户手改：归一化后写入并锁定；归一化为空视为无效（不覆盖），返回实际保存的标签。
    @discardableResult
    public func setUserGenres(_ rawTags: [String], for track: TrackID) async -> [String] {
        let tags = GenreVocabulary.normalize(rawTags)
        guard !tags.isEmpty else { return await record(for: track)?.tags ?? [] }
        await put(GenreRecord(tags: tags, source: .user, locked: true, checkedAt: clock()), for: track)
        return tags
    }

    /// 恢复自动：解除锁定并删除记录（下次读取重新走本地标签/外部）。
    public func clearUserLock(for track: TrackID) async {
        sessionAttempted.remove(track.key)
        await remove(track)
    }

    /// 外部补全（iTunes / Last.fm）：只补缺/加标签，不删除已有、不覆盖用户锁定；
    /// 空结果只记检查时间，不覆盖已有标签。
    @discardableResult
    public func storeExternal(_ rawTags: [String], source: GenreSource, for track: TrackID,
                              releaseYear: Int? = nil) async -> Bool {
        guard source.isExternal else { return false }
        let existing = await record(for: track)
        if existing?.locked == true { return false }
        var incoming = rawTags
        if let releaseYear, let decade = GenreVocabulary.decadeName(for: releaseYear) {
            incoming.append(decade)
        }
        let normalized = GenreVocabulary.normalize(incoming)
        let before = existing?.tags ?? []
        let merged = GenreVocabulary.normalize(before + normalized)
        let added = merged.contains { !before.contains($0) }
        let now = clock()
        if merged.isEmpty {
            if var record = existing {
                record.externalCheckedAt = now
                await put(record, for: track)
            } else {
                await put(GenreRecord(tags: [], source: source, locked: false,
                                      externalCheckedAt: now), for: track)
            }
            return false
        }
        var updated = existing ?? GenreRecord(tags: [], source: source, locked: false)
        updated.tags = merged
        if before.isEmpty { updated.source = source }
        if added {
            updated.externalSource = source
            var sources = updated.externalSources ?? existing?.externalSource.map { [$0] } ?? []
            if !sources.contains(source) { sources.append(source) }
            updated.externalSources = sources
        }
        updated.externalCheckedAt = now
        updated.releaseYear = releaseYear ?? existing?.releaseYear
        if updated.checkedAt == nil { updated.checkedAt = now }
        await put(updated, for: track)
        return added
    }

    private func shouldAttemptExternal(_ record: GenreRecord?) -> Bool {
        guard !lookups.isEmpty, record?.locked != true else { return false }
        if let checked = record?.externalCheckedAt,
           clock().timeIntervalSince(checked) < GenrePolicies.externalRefreshInterval {
            return false
        }
        return true
    }

    private func enrich(track: TrackID, seed: GenreLookupSeed,
                        existing: GenreRecord?) async -> GenreRecord? {
        guard !sessionAttempted.contains(track.key) else { return existing }
        sessionAttempted.insert(track.key)
        var current = existing
        for provider in lookups {
            let tags = current?.tags ?? []
            // 已到目标线，或已具备“曲风+语种+年代”基础覆盖：不再多打外部接口。
            if tags.count >= GenrePolicies.targetMinimumTags { break }
            if GenreVocabulary.hasCoreCoverage(tags) { break }
            if let result = await provider.lookup(seed) {
                _ = await storeExternal(result.tags, source: result.source, for: track,
                                        releaseYear: result.releaseYear)
                current = await record(for: track)
            }
        }
        return current
    }

    private func readLocalGenres(for track: TrackID) async -> (tags: [String], year: Int?) {
        guard let reader, let url = await locator?.localURL(for: track) else { return ([], nil) }
        guard let facts = await reader.facts(atPath: url.path) else { return ([], nil) }
        var raw: [String] = []
        if let genre = facts.genre { raw.append(genre) }
        let base = GenreVocabulary.normalize(raw)
        if let year = facts.year, let decade = GenreVocabulary.decadeName(for: year) {
            return (GenreVocabulary.normalize(base + [decade]), year)
        }
        return (base, facts.year)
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
