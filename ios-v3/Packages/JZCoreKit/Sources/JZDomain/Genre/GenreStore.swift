import Foundation
import JZCore

/// 曲风来源（T89 起只读自动：本地文件 GENRE > 外部补全；`user` 仅为旧文件解码兼容，迁移时丢弃）。
public enum GenreSource: String, Codable, Sendable, Equatable {
    case user
    case localFile
    case itunes
    case lastFM
    case qq
    case kugou
    case netease
    /// 自动检查过但没有可靠标签（避免同曲重复查网络）；不是“本地标签/手动”。
    case auto

    /// 外部只读补全来源（允许 storeExternal 写入）。
    public var isExternal: Bool {
        switch self {
        case .itunes, .lastFM, .qq, .kugou, .netease: return true
        case .user, .localFile, .auto: return false
        }
    }
}

/// 外部补全的结果：标签 + 是否触发 403/429 红线（后台批量据此立即停）+ 是否真的发过外部请求（节流用）。
public struct GenreEnrichOutcome: Sendable, Equatable {
    public let tags: [String]
    public let rateLimited: Bool
    public let didLookup: Bool

    public init(tags: [String], rateLimited: Bool = false, didLookup: Bool = false) {
        self.tags = tags
        self.rateLimited = rateLimited
        self.didLookup = didLookup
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

/// 曲风唯一仓库（T81/T82/T89/T90）：受控词表 + 本地文件 GENRE/年份 + 外部补全的单一真值源。
///
/// - 读取顺序：本地文件标签/缓存（离线、立即显示）→ 外部补全（只由唯一后台预取队列触发，
///   可靠标签不足目标线且过 TTL 才查）；
/// - 外部只能“补缺/加标签”，绝不删除已有标签；标签全自动、只读（T89 已移除手动编辑/锁定，
///   旧手动记录在加载迁移时丢弃）；403/429 立即停整个后台批次；
/// - 归一化只走 `GenreVocabulary`（禁止在调用点另写一份映射或猜标签）。
public actor GenreStore {
    private let json: JSONFileStore
    private let path: String
    private let reader: (any TagReadingPort)?
    private let locator: (any LocalAudioLocating)?
    private let diagnostics: (any DiagnosticsPort)?
    private let lookups: [any GenreLookupProviding]
    private let clock: @Sendable () -> Date
    /// 外部补全前先等播放解析空闲（T91：标签网络永不抢首播预算）。
    private let waitForExternalClearance: (@Sendable () async -> Void)?
    private var records: [String: GenreRecord]?
    /// 同一会话内已尝试过外部补全的曲目（失败也不重复请求）。
    private var sessionAttempted: Set<String> = []

    public init(files: any FileStore,
                reader: (any TagReadingPort)? = nil,
                locator: (any LocalAudioLocating)? = nil,
                path: String = GenrePolicies.storePath,
                diagnostics: (any DiagnosticsPort)? = nil,
                lookups: [any GenreLookupProviding] = [],
                waitForExternalClearance: (@Sendable () async -> Void)? = nil,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.json = JSONFileStore(files: files)
        self.path = path
        self.reader = reader
        self.locator = locator
        self.diagnostics = diagnostics
        self.lookups = lookups
        self.waitForExternalClearance = waitForExternalClearance
        self.clock = now
    }

    /// 只读本地/缓存（不联网）：本地文件 GENRE/年份只在无标签时读一次并落缓存。
    public func cachedGenres(for track: TrackID) async -> [String] {
        var record = await record(for: track)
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
        return record?.tags ?? []
    }

    /// 外部补全（唯一入口，只由 `GenrePrefetchEngine` 后台队列调用）：只补缺/加标签，不删除已有；
    /// 达到目标线或 30 天 TTL 内不查；403/429 立即停并返回 rateLimited。
    public func enrichIfNeeded(for track: TrackID, seed: GenreLookupSeed) async -> GenreEnrichOutcome {
        _ = await cachedGenres(for: track)
        let record = await record(for: track)
        let current = record?.tags ?? []
        guard !lookups.isEmpty,
              current.count < GenrePolicies.targetMinimumTags,
              shouldAttemptExternal(record) else {
            return GenreEnrichOutcome(tags: current)
        }
        let (updated, rateLimited, didLookup) = await enrich(track: track, seed: seed, existing: record)
        return GenreEnrichOutcome(tags: updated?.tags ?? [], rateLimited: rateLimited,
                                  didLookup: didLookup)
    }

    public func record(for track: TrackID) async -> GenreRecord? {
        await loadAll()[track.key]
    }

    /// 外部补全（iTunes / Last.fm / 平台）：只补缺/加标签，不删除已有；
    /// 空结果只记检查时间，不覆盖已有标签。
    @discardableResult
    public func storeExternal(_ rawTags: [String], source: GenreSource, for track: TrackID,
                              releaseYear: Int? = nil) async -> Bool {
        guard source.isExternal else { return false }
        let existing = await record(for: track)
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
        guard !lookups.isEmpty else { return false }
        if let checked = record?.externalCheckedAt,
           clock().timeIntervalSince(checked) < GenrePolicies.externalRefreshInterval {
            return false
        }
        return true
    }

    private func enrich(track: TrackID, seed: GenreLookupSeed,
                        existing: GenreRecord?) async -> (GenreRecord?, Bool, Bool) {
        guard !sessionAttempted.contains(track.key) else { return (existing, false, false) }
        sessionAttempted.insert(track.key)
        var current = existing
        var sawAnyProviderResult = false
        var didLookup = false
        for provider in lookups {
            let tags = current?.tags ?? []
            // 已到目标线，或已具备“曲风+语种+年代”基础覆盖：不再多打外部接口。
            if tags.count >= GenrePolicies.targetMinimumTags { break }
            if GenreVocabulary.hasCoreCoverage(tags) { break }
            if let wait = waitForExternalClearance { await wait() }
            didLookup = true
            let outcome = await provider.lookupOutcome(seed)
            if outcome.rateLimited {
                diagnostics?.record("genre-rate-limited:\(track.key)", level: .warning)
                return (current, true, didLookup)
            }
            if let result = outcome.result {
                sawAnyProviderResult = true
                _ = await storeExternal(result.tags, source: result.source, for: track,
                                        releaseYear: result.releaseYear)
                current = await record(for: track)
            }
        }
        if !sawAnyProviderResult {
            // 查过但没命中任何可靠标签：记检查时间，避免每次启动反复打同一首。
            let now = clock()
            var record = current ?? GenreRecord(tags: [], source: .auto, locked: false)
            record.externalCheckedAt = now
            if record.checkedAt == nil { record.checkedAt = now }
            await put(record, for: track)
            current = record
        }
        return (current, false, didLookup)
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
            // T89：老板口径「标签全自动、历史手改也改回自动」——旧手动锁定/手动来源记录一次性丢弃。
            let automatic = value.filter { !$0.value.locked && $0.value.source != .user }
            records = automatic
            if automatic.count != value.count {
                diagnostics?.record("genre-store:manual-migrated:\(value.count - automatic.count)",
                                    level: .info)
                await save(automatic)
            }
            return automatic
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

    private func save(_ all: [String: GenreRecord]) async {
        do {
            try await json.save(all, to: path)
        } catch {
            diagnostics?.record("genre-store-save-failed", level: .error)
        }
    }
}
