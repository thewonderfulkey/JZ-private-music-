import Foundation
import JZCore

/// 发现页缓存键：一个键一个文件，文件名稳定、可读、可证据核对（plan §2.1）。
/// 本地日不放进文件名（每天覆盖同一个文件；日键在 `DiscoverCacheEnvelope.day`）。
public enum DiscoverCacheKey: Hashable, Sendable {
    case section(DiscoverSectionID)
    /// 广场分页：hot p1 复用 `section-playlistSquare`（与首页模块同一份缓存）；new p1 独立；p≥2 不落盘。
    case squarePage(PlaylistSquareSort, page: Int)
    case playlistDetail(String)
    case artistDirectory(category: Int, prefix: String, page: Int)
    case artistSongs(artistID: String, page: Int)
    // S2
    /// 网易歌单广场（来源=网易；分页；p1 与首页网易歌单子行共用同一份缓存/请求）。
    case neteaseSquare(page: Int)
    /// 网易歌单详情（`netease-playlist-v2-<id>.json`，本地日；v2 = 2026-12-26 起按 trackIds 补全歌曲，
    /// 旧 v1 文件可能只有截断的前 10 首，不复用）。
    case neteasePlaylistDetail(String)
    /// B 站期数索引（`bili-periods-<hot|creation>.json`，本地日）。
    case biliPeriods(BiliChartKind)
    /// B 站某一期榜单（`bili-chart-<listID>.json`，按期缓存；跨日仍可用，新期由 `all_period` 发现）。
    case biliChart(listID: Int)

    public static let fileExtension = ".json"

    /// 实际文件名（含 `.json`）：`<key>.json`（plan §2.1）。
    public var fileName: String {
        switch self {
        case .section(let id):
            return "section-\(id.rawValue)\(Self.fileExtension)"
        case .squarePage(let sort, let page):
            if sort == .hot, page == 1 {
                return "section-\(DiscoverSectionID.playlistSquare.rawValue)\(Self.fileExtension)"
            }
            return "square-\(sort.rawValue)-p\(page)\(Self.fileExtension)"
        case .playlistDetail(let id):
            return "playlist-\(Self.sanitize(id))\(Self.fileExtension)"
        case .artistDirectory(let category, let prefix, let page):
            return "artists-\(Self.categoryKey(category))-\(Self.prefixKey(prefix))-p\(page)"
                + Self.fileExtension
        case .artistSongs(let artistID, let page):
            return "artist-\(Self.sanitize(artistID))-p\(page)\(Self.fileExtension)"
        case .neteaseSquare(let page):
            // v2：网易歌单广场改为 100/页 + 服务端 total；旧 30 张缓存（v1）不再复用。
            return "square-netease-v2-p\(page)\(Self.fileExtension)"
        case .neteasePlaylistDetail(let id):
            return "netease-playlist-v2-\(Self.sanitize(id))\(Self.fileExtension)"
        case .biliPeriods(let kind):
            return "bili-periods-\(kind.key)\(Self.fileExtension)"
        case .biliChart(let listID):
            return "bili-chart-\(listID)\(Self.fileExtension)"
        }
    }

    /// section 级缓存用大上限；详情/分页缓存用详情上限（`DiscoverCacheLocation` 唯一口径）。
    public var isSection: Bool {
        switch self {
        case .section:
            return true
        case .squarePage(let sort, let page):
            return sort == .hot && page == 1
        case .playlistDetail, .artistDirectory, .artistSongs,
             .neteaseSquare, .neteasePlaylistDetail, .biliPeriods, .biliChart:
            return false
        }
    }

    public var maxBytes: Int {
        isSection ? DiscoverCacheLocation.maxSectionFileBytes
            : DiscoverCacheLocation.maxDetailFileBytes
    }

    /// 分类：0（全部）→ `all`；其余用分类 id（plan §2.1 `artists-<category|all>-…`）。
    private static func categoryKey(_ category: Int) -> String {
        category == DiscoverArtistDirectory.allCategoryID ? "all" : String(category)
    }

    /// 字母：空串或「热门」→ `hot`；A–Z 原样；其它非法字符走 sanitize。
    private static func prefixKey(_ prefix: String) -> String {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == DiscoverArtistDirectory.hotLetter { return "hot" }
        return sanitize(trimmed)
    }

    /// 路径安全：只保留 ASCII 字母数字、`-`、`_`；其余替换 `_` 并去掉首尾下划线。
    private static func sanitize(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let pieces = raw.unicodeScalars.map { scalar -> String in
            if scalar.isASCII, allowed.contains(scalar) { return String(scalar) }
            return "_"
        }
        let trimmed = pieces.joined().trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return trimmed.isEmpty ? "x" : trimmed
    }
}

/// 发现页缓存编解码器：在 `DiscoverCacheBacking` 之上统一封装信封、大小上限、损坏降级与诊断。
///
/// 约定：
/// - section 键（含 hot p1）的 payload 一律是 `DiscoverSectionContent`（文件自带 section 身份）；
///   详情键的 payload 是各自具体类型。
/// - 读：文件缺失/损坏/超大/schema 更新 → `nil`（即 miss，记诊断不崩）。
/// - 写：编码失败/超大/backing 抛错 → 记诊断、返回 `false`，**不向 UI 抛错**（FR-HOME-005）。
public struct DiscoverCacheCodec: Sendable {
    public let backing: any DiscoverCacheBacking
    public let diagnostics: any DiagnosticsPort
    public let now: @Sendable () -> Date

    public init(backing: any DiscoverCacheBacking,
                diagnostics: any DiagnosticsPort,
                now: @escaping @Sendable () -> Date = Date.init) {
        self.backing = backing
        self.diagnostics = diagnostics
        self.now = now
    }

    // MARK: - 纯编解码

    public static func encode<Payload: Codable & Sendable & Equatable>(
        _ payload: Payload, day: LocalDay, savedAt: Date
    ) -> Data? {
        let envelope = DiscoverCacheEnvelope(day: day, payload: payload, savedAt: savedAt)
        do {
            return try JSONEncoder().encode(envelope)
        } catch {
            return nil
        }
    }

    /// 解码信封；`maxBytes` 非空时先做大小闸。损坏、schema 比当前新、超限 → `nil`（miss）。
    public static func decode<Payload: Codable & Sendable & Equatable>(
        _ type: Payload.Type, from data: Data, maxBytes: Int? = nil
    ) -> DiscoverCacheEnvelope<Payload>? {
        if let maxBytes, data.count > maxBytes { return nil }
        do {
            let envelope = try JSONDecoder().decode(DiscoverCacheEnvelope<Payload>.self, from: data)
            guard envelope.schema >= 1,
                  envelope.schema <= DiscoverCacheEnvelope<Payload>.currentSchema else { return nil }
            return envelope
        } catch {
            return nil
        }
    }

    // MARK: - 文件读写

    /// 同步读（`@MainActor` 首帧 prime 也可直接调用）；任何 miss 都返回 `nil`，不抛错。
    public func read<Payload: Codable & Sendable & Equatable>(
        _ type: Payload.Type, key: DiscoverCacheKey
    ) -> DiscoverCacheEnvelope<Payload>? {
        Self.readEnvelope(type, key: key, backing: backing, diagnostics: diagnostics)
    }

    /// 写一个缓存文件；成功返回 `true`。写失败只记诊断、返回 `false`，调用方结果不受影响。
    @discardableResult
    public func write<Payload: Codable & Sendable & Equatable>(
        _ payload: Payload, key: DiscoverCacheKey, day: LocalDay
    ) async -> Bool {
        guard let data = Self.encode(payload, day: day, savedAt: now()) else {
            diagnostics.record("discover-cache.encode-failed \(key.fileName)", level: .warning)
            return false
        }
        guard data.count <= key.maxBytes else {
            diagnostics.record("discover-cache.too-large \(key.fileName)", level: .warning)
            return false
        }
        do {
            try await backing.write(data, fileName: key.fileName)
            return true
        } catch let failure {
            diagnostics.record("discover-cache.write-failed \(key.fileName): \(failure)",
                               level: .warning)
            return false
        }
    }

    public func remove(key: DiscoverCacheKey) async {
        await backing.remove(fileName: key.fileName)
    }

    // MARK: - 首帧 prime

    /// 同步预读所有可解码的 section 文件（含旧日；坏/超大/schema 新/内容 section 不符 → 跳过）。
    /// 返回的 `day` 供引擎判断「当日命中零请求」还是「旧日先展示再重取」。
    public func primeSections() -> DiscoverPrimedCache {
        var primed: DiscoverPrimedCache = [:]
        for fileName in backing.listFileNames().sorted() {
            guard let id = Self.sectionID(fromFileName: fileName) else { continue }
            let key = DiscoverCacheKey.section(id)
            guard let envelope = Self.readEnvelope(DiscoverSectionContent.self, key: key,
                                                   backing: backing, diagnostics: diagnostics)
            else { continue }
            guard envelope.payload.sectionID == id else {
                diagnostics.record("discover-cache.section-mismatch \(fileName)", level: .warning)
                continue
            }
            primed[id] = DiscoverPrimedSection(day: envelope.day, content: envelope.payload)
        }
        return primed
    }

    /// 同步预读子行缓存（S2：网易歌单子行 = `square-netease-v2-p1.json` 的 items；含旧日，供引擎判断零请求/先旧后取）。
    public func primeSubRows() -> DiscoverPrimedSubRows {
        var primed: DiscoverPrimedSubRows = [:]
        let key = DiscoverCacheKey.neteaseSquare(page: 1)
        if let envelope = Self.readEnvelope(PlaylistSquarePage.self, key: key,
                                            backing: backing, diagnostics: diagnostics) {
            primed[.neteasePlaylists] = DiscoverPrimedSubRow(day: envelope.day,
                                                              items: envelope.payload.items)
        }
        return primed
    }

    // MARK: - 内部

    private static func readEnvelope<Payload: Codable & Sendable & Equatable>(
        _ type: Payload.Type, key: DiscoverCacheKey,
        backing: any DiscoverCacheBacking, diagnostics: any DiagnosticsPort
    ) -> DiscoverCacheEnvelope<Payload>? {
        guard let data = backing.readSync(key.fileName) else { return nil }
        guard data.count <= key.maxBytes else {
            diagnostics.record("discover-cache.oversize \(key.fileName)", level: .warning)
            return nil
        }
        guard let envelope = Self.decode(type, from: data, maxBytes: key.maxBytes) else {
            diagnostics.record("discover-cache.decode-failed \(key.fileName)", level: .warning)
            return nil
        }
        return envelope
    }

    /// `section-<rawValue>.json` → section id（也容忍不带扩展名的裸 key）。
    private static func sectionID(fromFileName fileName: String) -> DiscoverSectionID? {
        guard fileName.hasPrefix("section-") else { return nil }
        var raw = String(fileName.dropFirst("section-".count))
        if raw.hasSuffix(DiscoverCacheKey.fileExtension) {
            raw = String(raw.dropLast(DiscoverCacheKey.fileExtension.count))
        }
        return DiscoverSectionID(rawValue: raw)
    }
}
