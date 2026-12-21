import Foundation

/// 歌单导入（IMP）上限与错误码唯一表（G01：数字只在这里出现）。
///
/// 口径见 `work/m8-6-playlist-import-audit.md` §4 与 `work/m8-6-plan.md` §E：
/// 四平台公开歌单 → 本地快照；单歌单 ≤1000 首；整次失败不落盘；旧版 2001 纪元秒归一化。
public enum ImportPolicies {
    /// 单歌单最多导入多少首（四家统一，QQ 单包也截断）。
    public static let maxSongs = 1000
    /// 酷我 / 酷狗每页条数；酷我 `wapi` 单页上限 100；酷狗 `special/song` 每页 100。
    public static let pageSize = 100
    /// 网易 `api/song/detail` 批量补歌每批 id 数（旧版实测 200 正常、500 回空）。
    public static let neteaseSongBatch = 200
    /// 分页平台最多翻多少页（与 maxSongs/pageSize 对齐；防止异常 total 导致无限翻页）。
    public static let maxPages = 10
    /// 旧版未设置 `dateEncodingStrategy` 的 Swift `JSONEncoder` 默认是 2001 纪元秒；
    /// 低于该阈值视为旧值，加 `legacyDateOffset` 转 Unix 秒；新写入一律 Unix 秒。
    public static let legacyDateCutoff: Double = 1_000_000_000
    public static let legacyDateOffset: Double = 978_307_200
    /// 403/429：立即停、不重试（映射到 `ImportFailureCode.rateLimited` 人话）。
    public static let rateLimitStatuses: Set<Int> = [403, 429]
    /// HTTPS 默认端口（短链最终 URL 只接受 https 默认端口，避免被带到奇怪端口）。
    public static let httpsPort = 443
    /// 平台 API 成功状态码区间（非 2xx 由适配器映射；403/429 先走限流码）。
    public static let successStatusRange = 200..<300
    /// 短链首跳允许 2xx/3xx（3xx 可直接读 Location；最终 URL 仍须过 host 白名单）。
    public static let redirectStatusRange = 200..<400
    /// 酷狗封面 `{size}` 占位替换值（旧版 400；与现有搜索封面 500 口径不同，导入按旧版 400）。
    public static let kugouCoverSize = 400
    /// 网易 `dt`/`duration` 是毫秒 → 秒。
    public static let millisecondsPerSecond: Double = 1000
    /// 酷狗 gcid 前缀。
    public static let kugouGcidPrefix = "gcid_"
}

/// 歌单导入业务失败码（`AppFailure.unknown(code)`；`FailureCopy.message(for:)` 统一转人话）。
///
/// 传输层错误（offline/timeout/cancelled/httpStatus/decodeFailed）继续用 `AppFailure` 既有分支。
public enum ImportFailureCode {
    /// 不是四家歌单链接（单曲/专辑/歌手页、乱文都归这里）。
    public static let linkUnrecognized = "playlist-link-unrecognized"
    /// 短链展开后不是可识别的歌单页（含最终 host 不在白名单）。
    public static let shortLinkUnresolved = "playlist-short-link-unresolved"
    /// 四家之外/适配器缺失。
    public static let platformUnsupported = "playlist-platform-unsupported"
    /// 歌单打不开（私密/失效/平台业务码失败/酷狗 H5 解析不出 specialid 之外的打不开）。
    public static let unavailable = "playlist-unavailable"
    /// 歌单为空（或平台只回空曲目）。
    public static let empty = "playlist-empty"
    /// 酷狗 gcid H5 页里抠不出数字 specialid。
    public static let gcidUnresolved = "playlist-gcid-unresolved"
    /// 已有导入在进行（并发导入/导入中删除/清空被拒）。
    public static let busy = "playlist-import-busy"
    /// 本地歌单数据不可读（坏文件且无备份/迁移保存失败）；不静默覆盖。
    public static let storeUnreadable = "playlist-import-store-unreadable"
    /// 403/429 限流/拒绝：立即停、不重试。
    public static let rateLimited = "playlist-rate-limited"
}
