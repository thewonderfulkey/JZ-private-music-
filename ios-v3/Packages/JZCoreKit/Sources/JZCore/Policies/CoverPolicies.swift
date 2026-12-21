import Foundation

// MARK: - 封面来源契约（M8-6 T7；一套 CoverEngine 的输入/输出）

/// 一次封面解析请求：输入**展示身份快照**（`DisplayedTrack`），不接收解析 seed，不修改 track。
///
/// - `existingURL`：调用方已经持有的封面地址提示（`fallbackURL`/`track.coverURL`/本地旁车路径）；
///   解析器据此决定是否登记为当前选择、是否跳过已判死的地址。
/// - `localCoverHint`：下载/导入旁车路径提示（可空；解析器还会经本地定位端口查 `Download/Cover/...`）。
/// - 兜底结果只作为图片展示来源，**不回写** `DisplayedTrack.coverURL` 或任何收藏/最近/下载记录。
public struct CoverQuery: Equatable, Sendable {
    public let track: DisplayedTrack
    public let existingURL: String?
    public let localCoverHint: String?

    public init(track: DisplayedTrack,
                existingURL: String? = nil,
                localCoverHint: String? = nil) {
        self.track = track
        self.existingURL = existingURL
        self.localCoverHint = localCoverHint
    }

    /// 解析/缓存键：TrackID + 歌名/歌手/专辑/版本类（不把 duration 放进键：搜索候选时长的 0/实测差异不该造成两套缓存）。
    public var cacheKey: String {
        CoverPolicy.cacheKey(for: track)
    }
}

/// 封面解析结果：可远程 URL、本地旁车路径（`Download/Cover/...` 或绝对路径）、或没有可用封面。
public enum CoverResolution: Equatable, Sendable {
    case remote(String)
    case local(String)
    case none

    public var imageURLString: String? {
        switch self {
        case .remote(let value): return value
        case .local(let value): return value
        case .none: return nil
        }
    }

    public var isNone: Bool {
        if case .none = self { return true }
        return false
    }
}

/// 封面解析端口（JZCore 契约；JZNetwork 提供唯一 live 实现，测试用 fake）。
///
/// `TrackArtwork` 只依赖本协议：
/// 1. 先直接展示已有 URL/本地旁车（不搜索）；
/// 2. 为空或图片加载失败时，调 `cover(for:)` 取兜底来源；
/// 3. 图片加载失败时回报 `reportImageFailure(urlString:for:)`，由 resolver 记死链并降级。
public protocol CoverResolving: Sendable {
    func cover(for query: CoverQuery) async -> CoverResolution

    /// 图片加载/解码失败后的反馈（判死 URL + 记负缓存）。默认空实现，便于测试/预览 fake。
    func reportImageFailure(urlString: String, for query: CoverQuery) async

    /// 该 URL 是否仍在死链 TTL 内（TrackArtwork 据此跳过“已知死”的直读 URL，避免每次出现都重拉 404）。
    /// 默认 false（无 resolver/测试 fake 不拦直读）。
    func isKnownDeadURL(_ urlString: String) async -> Bool
}

public extension CoverResolving {
    func reportImageFailure(urlString: String, for query: CoverQuery) async {}
    func isKnownDeadURL(_ urlString: String) async -> Bool { false }
}

/// 封面兜底的一“腿”（一次外部查询；按 `CoverPolicy.legOrder` 顺序取腿，最多 `maxExternalLookups` 条）。
public enum CoverLeg: String, Equatable, Sendable, CaseIterable {
    /// 同平台 ID 精确补图（网易 `/api/song/detail`；只对 `.netease` 且数字 platformID）。
    case samePlatformDetail
    /// QQ 搜索（`albummid` → `y.gtimg.cn` 封面）。
    case qq
    /// 酷狗搜索（`union_cover`；拒歌手头像/旧图床）。
    case kugou
    /// iTunes Search（tw→hk，artwork 100→600；兜底）。
    case itunes
}

// MARK: - 封面策略（唯一规则源；预算/并发/TTL/身份闸/平台例外）

/// 封面兜底的唯一策略源：与 `ImagePolicy`（图片字节/归一化）、`IdentityEngine`（同曲判定）分工明确。
///
/// 老板 2026-12-21 拍板：恢复统一跨源兜底、严格身份、每首最多 2 次外部查询、只解析可见、
/// 并发 ≤2、缓存/死链 TTL、离线短路、B 站行不兜底、不回写记录。
public enum CoverPolicy {
    // MARK: 请求预算
    /// 每首歌最多 2 次外部查询（同平台详情 1 次 + 最多 1 次跨平台；或 QQ + 酷狗/iTunes 共 2 次）。
    public static let maxExternalLookups = 2
    /// 全局同时进行的封面解析任务上限（图片字节抓取由 `RemoteImageLoaderLive` 单独限 4）。
    public static let maxConcurrentResolutions = 2
    /// 单条外部查询超时（旧版 5s；新版取 4s，单首总预算 8s）。
    public static let legTimeout = Duration.seconds(4)
    /// 单首歌解析总超时（从进入 resolver 起算）。
    public static let totalTimeout = Duration.seconds(8)
    /// 每 >=60 秒最多发起的外部解析次数（防滚动/循环风暴）。
    public static let maxLookupsPerMinute = 20
    /// 每次 App 启动最多发起的外部解析次数。
    public static let maxLookupsPerLaunch = 60
    /// 每腿搜索候选条数（与旧版 `searchLimit=10` 一致）。
    public static let searchLimit = 10
    /// 网易搜索批量补图时一次 `/api/song/detail?ids=` 的最多 ID 数（旧版 20 首一次）。
    public static let maxBatchDetailIDs = 20
    /// 解析缓存/死链/失败表的最大条数（超出按最早条目淘汰；防无限增长）。
    public static let maxCacheEntries = 500

    // MARK: 缓存 / 死链 / 退避（秒）
    /// 成功解析结果缓存 30 天（按 `cacheKey`；图片字节另有 LRU）。
    public static let successTTL: TimeInterval = 30 * 24 * 3600
    /// 硬失败（所有源都无匹配/无图）缓存 24 小时：期内不再重跑搜索链。
    public static let hardFailureTTL: TimeInterval = 24 * 3600
    /// 瞬态失败（超时/离线/429 等）退避序列；用尽后按最后一档。
    public static let transientBackoff: [TimeInterval] = [5 * 60, 30 * 60]
    /// 图片 URL 判死 TTL（加载失败后 24h 内不再尝试该 URL）。
    public static let deadURLTTL: TimeInterval = 24 * 3600

    // MARK: 身份闸 / 平台策略
    /// 是否需要/允许跨源搜索兜底：B 站榜行严格只认行内 `mv_cover`（FR-HOME-009），禁止兜底。
    public static func allowsFallback(_ track: DisplayedTrack) -> Bool {
        !track.isBilibiliChartRow
    }

    /// 腿顺序（架构 §5.8“先本平台、再其它平台、最后 iTunes”的预算版）：
    /// - 网易：同平台 ID 精确补图 → QQ → iTunes → 酷狗（默认预算 2，前两腿）；
    /// - QQ：QQ → iTunes → 酷狗；
    /// - 酷狗：酷狗 → QQ → iTunes；
    /// - 酷我（搜索/榜单本身无封面字段）：QQ → iTunes → 酷狗；
    /// - 本地/导入（无平台 ID）：QQ → iTunes → 酷狗。
    /// 实际执行最多 `maxExternalLookups` 条腿；`samePlatformDetail` 只对 `.netease` 且数字 ID 生效。
    public static func legOrder(for track: DisplayedTrack) -> [CoverLeg] {
        switch track.platform {
        case .qq: return [.qq, .itunes, .kugou]
        case .kugou: return [.kugou, .qq, .itunes]
        case .netease:
            let numericID = !track.id.raw.isEmpty && track.id.raw.allSatisfy(\.isNumber)
            return numericID ? [.samePlatformDetail, .qq, .itunes, .kugou] : [.qq, .itunes, .kugou]
        case .kuwo: return [.qq, .itunes, .kugou]
        case .local: return [.qq, .itunes, .kugou]
        }
    }

    /// 解析/缓存键：TrackID + 身份键 + 版本类 + 专辑身份（元数据改了键就变；同曲跨屏一致靠同一 TrackID）。
    public static func cacheKey(for track: DisplayedTrack) -> String {
        let identity = IdentityEngine.identityKey(track.recordingRef)
        let version = IdentityEngine.classifyVersion(track.title).rawValue
        let album = IdentityEngine.identityKey(title: track.album)
        return "\(track.id.key)|\(identity)|\(version)|\(album)"
    }

    /// 判死/拒收的封面地址特征（旧版教训：酷狗歌手头像/旧图床、酷我 starheads 不是专辑封面）。
    /// 只做 URL 形状的硬拒收；真正的“是不是这首”仍走 `IdentityEngine`。
    public static func isRejectedCoverURL(_ raw: String) -> Bool {
        let low = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !low.isEmpty else { return true }
        for marker in ["singerimg", "softhead", "imgessl", "/starheads/", "starheads"] {
            if low.contains(marker) { return true }
        }
        return false
    }

    /// 解析请求是否有最低限度的身份信息（空歌名无法可靠匹配；已有 URL 的直读不受此限）。
    public static func hasResolvableIdentity(_ track: DisplayedTrack) -> Bool {
        !IdentityEngine.identityKey(track.recordingRef).isEmpty
    }

    /// 允许的封面地址：经 `ImagePolicy` 归一化后的 https 远程地址，或本地旁车路径（`Download/Cover/...`、file URL、绝对路径）。
    /// 仅做形状判断；不读文件、不联网。
    public static func acceptedExistingSource(_ raw: String?) -> ImageSource? {
        guard let raw else { return nil }
        guard let source = ImagePolicy.source(for: raw) else { return nil }
        switch source {
        case .remote(let url):
            return isRejectedCoverURL(url) ? nil : .remote(url)
        case .local(let path):
            return .local(path)
        }
    }
}
