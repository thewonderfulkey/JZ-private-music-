import Foundation

public struct Deadline: Comparable, Sendable {
    public let instant: ContinuousClock.Instant

    public init(instant: ContinuousClock.Instant) {
        self.instant = instant
    }

    public static func after(_ budget: Duration) -> Deadline {
        Deadline(instant: ContinuousClock().now.advanced(by: budget))
    }

    public var remaining: Duration {
        ContinuousClock().now.duration(to: instant)
    }

    public func capped(by other: Deadline) -> Deadline {
        self < other ? self : other
    }

    public func check() throws(AppFailure) {
        guard remaining > .zero else { throw AppFailure.timeout }
    }

    public static func < (lhs: Deadline, rhs: Deadline) -> Bool {
        lhs.instant < rhs.instant
    }
}

public enum TimeBudget {
    public static let searchAllPlatforms = Duration.seconds(8)
    public static let firstAudio = Duration.seconds(8)
    public static let streamPerBackend = Duration.seconds(3)
    /// 取流单腿单次尝试预算（每条腿 3s 内给自动重试留时间；T18）。
    public static let streamAdapterAttempt = Duration.milliseconds(1500)
    public static let crossPlatformRescue = Duration.seconds(4)
    /// 搜索单腿单次尝试预算（总 8s 内给自动重试留时间；T18）。
    public static let searchAttempt = Duration.seconds(4)
    /// 外部榜单行（B 站榜）取流种子解析子预算：从 `firstAudio` 里切出，给取流/验真留时间（FR-SRC-002）。
    public static let externalSeedResolve = Duration.seconds(4)
    public static let lyrics = Duration.seconds(8)
    public static let suggestion = Duration.milliseconds(2500)
    public static let image = Duration.seconds(10)
    public static let streamSniff = Duration.seconds(2)
    /// 验真嗅探单次尝试预算（2s 内给自动重试留时间；T18）。
    public static let streamSniffAttempt = Duration.seconds(1)
    /// 下载选档单腿取流预算：2026-12-29 实测 kuwo.yaohu API 3.35–3.49s（《别离开》），
    /// 超过播放单腿 3s 会被提前砍掉 → 下载选档单独给 5s（在线播放预算不变，D-03/FR-SRC-002）。
    public static let downloadStreamPerBackend = Duration.seconds(5)
    /// 下载选档单腿单次尝试预算：覆盖 3.49s 实测；失败很快时仍在 5s 单腿预算内自动重试一次。
    public static let downloadStreamAdapterAttempt = Duration.seconds(4)
    /// 下载选档验真嗅探总预算：2026-12-29 实测 https FLAC Range 3.27s，播放 2s 会被砍掉。
    public static let downloadStreamSniff = Duration.seconds(5)
    /// 下载选档验真嗅探单次尝试预算（覆盖 3.27s 实测）。
    public static let downloadStreamSniffAttempt = Duration.seconds(4)
    /// 识曲 6 秒早问（只问酷狗）的单次请求预算（FR-REC-003）。
    public static let recognizeChannel = Duration.seconds(6)
    /// 识曲录满后酷狗/网易并行请求的每通道预算（比早问宽：含网易首次 wasm 指纹编译）。
    public static let recognizeFinalChannel = Duration.seconds(15)
    /// 识曲结果解析（候选搜索 + 同歌宽搜）的总预算；到点不再转圈（FR-REC-009）。
    public static let recognizeResolve = Duration.seconds(10)
    /// 识曲失败/没听出后的后台重试窗口（T131 R1）：App 非前台且开着后台识别时，音频会话与采集引擎
    /// 保活 45 秒；期间灵动岛「重试」在后台直接再听一轮（复用已激活会话），到点释放会话并收灵动岛。
    public static let recognizeRetryWindow = Duration.seconds(45)
    /// App 正常终止（applicationWillTerminate）时同步等待 ActivityKit 结束活动的上限；
    /// 强杀进程 iOS 没有回调，无法本地收活动（见 T131 需求）。
    public static let recognizeActivityTermination = Duration.seconds(2)
    public static let download = Duration.seconds(120)
    /// 下载解析（选档）总预算：本平台 + 跨平台补源 + 验真共用一个绝对截止（旧线 `DownloadResolver.collectDeadline = 15s`）。
    /// 2026-12-29 实测：四家搜索各 3.3–3.6s、酷我妖狐 API 3.49s、FLAC Range 嗅探 3.27s；
    /// 15s 不够「本平台 → 8s 补源搜索 → 5s 补源腿 → 5s 验真」走完，会把有真无损的源提前砍掉 → 放宽到 25s。
    public static let downloadResolve = Duration.seconds(25)
    /// 下载选档的跨平台补源搜索子预算：与 SearchEngine 自身总预算（`searchAllPlatforms` 8s）对齐，
    /// 不能 4s 就放弃（四家搜索里任一平台慢一点就永远找不到别家的无损）。
    public static let downloadRescueSearch = Duration.seconds(8)
    public static let discoverRequest = Duration.seconds(20)
    /// 发现页单次尝试预算（总 20s 内给自动重试留时间；T19）。
    public static let discoverAttempt = Duration.seconds(10)
    /// 歌手页「显示更多」总预算（T40：排队等待 + 尝试；失败立即显示，不再用 10s 窗口掩盖）。
    public static let artistMoreRequest = Duration.seconds(20)
    /// 歌手页「显示更多」单次尝试预算（T40：瞬态失败最多自动重试 1 次；6s + 0.2s + 6s < 20s）。
    public static let artistMoreAttempt = Duration.seconds(6)
    /// 酷我 `artistMusic` 连续请求最小间隔（T40：同一 IP 连点会触发服务端按频率限流（429「超过阈值」）；
    /// 串行 + 间隔避免触发限流。不是重试：429 仍由 `RetryPolicies.isRetryable` 硬拒绝）。
    public static let kuwoArtistMusicMinInterval = Duration.seconds(2)
    /// 选择器呈现确认看门狗（T43/UI #44）：present 只调用一次（零等待）；presentingViewController 的建立在
    /// 慢模拟器也可能晚于 1s，因此 5s 后才确认“始终没挂上”→ 有限重试一次 / 失败。不是 present 前等待。
    public static let pickerPresentConfirmTimeout = Duration.seconds(5)
    /// 选择器呈现被其它 modal 占用时的有限重试间隔（T43）。
    public static let pickerPresentRetryInterval = Duration.milliseconds(50)
    /// 助眠单个环境音取流预算（旧版 `SleepLibrary.fetch` 30s；FR-SLEEP-005）。
    public static let sleepAsset = Duration.seconds(30)
    /// 歌单导入（IMP）：短链展开一次 GET；只跟白名单短链，403/429 立即停。
    public static let playlistLinkResolve = Duration.seconds(10)
    /// 歌单导入：元信息/首包（QQ 单包、网易详情、酷我首屏、酷狗 H5/info）。
    public static let playlistMetadata = Duration.seconds(15)
    /// 歌单导入：单页曲目（酷我/酷狗每页 100；酷狗 gcid H5 实测 5.4s，留余量）。
    public static let playlistPage = Duration.seconds(15)
    /// 歌单导入：网易 `api/song/detail` 每批 200 个 id（旧实测约 4s/620KB，留余量）。
    public static let playlistSongBatch = Duration.seconds(15)
    /// 歌单导入：单次导入总预算（从点导入到保存；各步 deadline 均被它封顶）。
    public static let playlistImportTotal = Duration.seconds(60)
}

public extension Duration {
    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}

/// 取流时间档案：把「在线播放」与「下载选档」两套预算收在一处（调用点不写数字，G01）。
/// - playback：沿用 D-03 / FR-SRC-002 的起播预算（单腿 3s / 单次尝试 1.5s / 嗅探 2s / 嗅探尝试 1s），不增加在线等待；
/// - download：下载选档要查全所有源，按 2026-12-29 实测放宽（单腿 5s / 单次尝试 4s / 嗅探 5s / 嗅探尝试 4s）。
public struct StreamTimingProfile: Equatable, Sendable {
    public let perBackend: Duration
    public let adapterAttempt: Duration
    public let sniff: Duration
    public let sniffAttempt: Duration

    public static let playback = StreamTimingProfile(
        perBackend: TimeBudget.streamPerBackend,
        adapterAttempt: TimeBudget.streamAdapterAttempt,
        sniff: TimeBudget.streamSniff,
        sniffAttempt: TimeBudget.streamSniffAttempt)

    public static let download = StreamTimingProfile(
        perBackend: TimeBudget.downloadStreamPerBackend,
        adapterAttempt: TimeBudget.downloadStreamAdapterAttempt,
        sniff: TimeBudget.downloadStreamSniff,
        sniffAttempt: TimeBudget.downloadStreamSniffAttempt)
}

public extension TimeBudget {
    /// 曲风外部补全（iTunes/Last.fm）单次请求预算（T82）。
    static let genreLookup = Duration.seconds(6)
}
