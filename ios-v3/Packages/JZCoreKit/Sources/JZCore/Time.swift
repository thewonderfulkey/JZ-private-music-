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
    /// 识曲 6 秒早问（只问酷狗）的单次请求预算（FR-REC-003）。
    public static let recognizeChannel = Duration.seconds(6)
    /// 识曲录满后酷狗/网易并行请求的每通道预算（比早问宽：含网易首次 wasm 指纹编译）。
    public static let recognizeFinalChannel = Duration.seconds(15)
    /// 识曲结果解析（候选搜索 + 同歌宽搜）的总预算；到点不再转圈（FR-REC-009）。
    public static let recognizeResolve = Duration.seconds(10)
    public static let download = Duration.seconds(120)
    public static let discoverRequest = Duration.seconds(20)
    /// 发现页单次尝试预算（总 20s 内给自动重试留时间；T19）。
    public static let discoverAttempt = Duration.seconds(10)
    /// 歌手页「显示更多」恢复窗口（T34：点击后 10s 内保持加载；瞬态失败在窗口内自动重试，
    /// 失败文案不早于窗口结束显示；10s 后仍失败才显示手动重试兜底）。
    public static let artistMoreRequest = Duration.seconds(10)
    /// 歌手页「显示更多」单次尝试预算（T34：3s × 3 + 2×300ms 退避 = 9.6s < 10s）。
    public static let artistMoreAttempt = Duration.seconds(3)
    /// 导入入口等 SwiftUI Menu 高层临时窗口退场的上限（T36；无临时窗口时零等待）。
    public static let pickerOverlayDismissTimeout = Duration.milliseconds(1500)
    /// 退场等待轮询间隔（T36）。
    public static let pickerOverlayDismissPoll = Duration.milliseconds(30)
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
