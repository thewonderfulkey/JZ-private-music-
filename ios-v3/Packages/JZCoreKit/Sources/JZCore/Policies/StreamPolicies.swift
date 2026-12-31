import Foundation

/// 取流与验真的全部阈值（G01：数字只许出现在 Policies / TimeBudget）。
public enum StreamPolicies {
    // ── 头嗅探（FR-SRC-004）──
    /// Range 嗅探取多少字节："bytes=0-4095"
    public static let sniffHeadBytes = 4096
    /// 嗅探时多给一点余量，避免卡在裸超时上
    public static let sniffGraceSeconds: TimeInterval = 1

    // ── 占位/伪源（FR-SRC-005/006）──
    /// 历史占位提示音固定大小（约 181,521 B）
    public static let placeholderBytes: Int64 = 181_521
    /// 占位判定的容差
    public static let placeholderToleranceBytes: Int64 = 2_048
    /// 物理合理性：低于这个码率不是歌
    public static let minPlausibleKbps: Int64 = 32
    /// MP3 容器上限（MPEG-1 Layer III 最高约 320，留到 384）
    public static let mp3CeilingKbps: Int64 = 384
    /// 有损容器上限（m4a/ogg/aac）
    public static let lossyCeilingKbps: Int64 = 400
    /// 无损容器上限（DSD 之外的常见无损不超过 ~4600）
    public static let losslessCeilingKbps: Int64 = 6_000
    /// 无损下限（低于它就不是真无损）
    public static let losslessFloorKbps: Int64 = 500
    /// 320k 档的判定门槛
    public static let highTierKbps: Int64 = 296

    // ── 时长（FR-SRC-005 / FR-PLAY-015）──
    /// 实测时长与自报时长的容差（旧版 25s，保留同口径）
    public static let durationToleranceSeconds: Double = 25
    /// 剪辑片段的头部时长门槛（超过 60s 才可能不是整首）
    public static let clipHeaderSeconds: Double = 60
    /// 剪辑片段的体积门槛
    public static let clipMaxBytes: Int64 = 1_200_000

    // ── 换源（FR-SRC-007）──
    /// 同一首歌最多换几条源；全失败才按意图分流
    public static let maxSameSongSwitches = 3

    // ── 播放缓存（FR-PLAY-011 / T47）──
    /// 缓存身份 sidecar 的 schema 版本：v2 起必须记录“实际取到的来源录音”与后端；旧版无 schema 的
    /// sidecar 一律解码失败 → 缓存不复用（旧版曾把目标身份写进 sidecar，形成自证）。
    public static let playbackCacheSidecarSchema = 2

    // ── 可播容器 ──
    public static let playableContainers: Set<AudioContainer> = [
        .mp3, .m4a, .aac, .flac, .wav, .ogg,
    ]

    // ── 质量择优（FR-SRC-001 第 4 步）──
    /// 在线播放默认期望档；T108 分享与播放同一条取流口径（先到先用，不按档位召回全部源排序）。
    public static let playbackQuality: QualityTier = .high
    /// 更高档位的加分
    public static let tierBonus = 100
    /// 无损仅在无 320k 时接受（D-03）
    public static let losslessPenalty = 10
}

/// 取流顺序（FR-SRC-001），写死在一处，任何调用方不得重排。
public enum StreamOrder {
    public enum Step: String, CaseIterable, Sendable {
        case offlineShortCircuit
        case localOrCache
        case platformBackends
        case qualityPick
        case crossPlatformRescue
        case verify
        case available
    }

    public static let steps = Step.allCases
}
