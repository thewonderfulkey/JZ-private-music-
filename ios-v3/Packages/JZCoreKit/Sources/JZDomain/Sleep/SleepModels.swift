import Foundation
import JZCore

// MARK: - 标识

/// 环境音静态 slug（与 `TrackID` 隔离；preset JSON 的键是字符串）。
public struct SleepSoundID: RawRepresentable, Hashable, Codable, Sendable,
                           ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public var description: String { rawValue }

    // 单值字符串编码（preset JSON 里 `soundID` 是 "heavy-rain" 这样的字符串，不是 {"rawValue": ...}；
    // 与旧版 `sleep.customPresets.v1` 的 JSON 形态一致，便于人工核对与后续迁移）。
    public init(from decoder: Decoder) throws {
        self.rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// 9 个分类；声明顺序 = 分类胶囊顺序（旧版 8 类 + T80 在线钢琴「钢琴」）。
public enum SleepCategoryID: String, CaseIterable, Codable, Sendable, Hashable {
    case nature
    case rain
    case animals
    case things
    case places
    case transport
    case urban
    case noise
    /// T80：在线钢琴（无静态环境音条目：目录里 `sounds(in: .piano)` 为空；由引擎钢琴层驱动）。
    case piano
}

/// 内置组合固定 id；自定义组合为 UUID 字符串。
public struct SleepPresetID: RawRepresentable, Hashable, Codable, Sendable,
                            ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public var description: String { rawValue }

    // 单值字符串编码（preset JSON 里 `id` 是 "rainy-night"/UUID 字符串；与旧版 JSON 形态一致）。
    public init(from decoder: Decoder) throws {
        self.rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - 目录

public struct SleepSound: Identifiable, Hashable, Codable, Sendable {
    public let id: SleepSoundID
    public let name: String
    public let english: String
    public let category: SleepCategoryID
    public let symbol: String
    /// 相对路径（`/sounds/<category>/<id>.<ext>`）；完整 URL 只由 `SleepSourceAdapter` 生成。
    public let path: String
    public let fileExtension: String

    public init(id: SleepSoundID, name: String, english: String, category: SleepCategoryID,
                symbol: String, path: String, fileExtension: String) {
        self.id = id
        self.name = name
        self.english = english
        self.category = category
        self.symbol = symbol
        self.path = path
        self.fileExtension = fileExtension
    }
}

public struct SleepCategory: Identifiable, Hashable, Sendable {
    public let id: SleepCategoryID
    public let name: String
    public let symbol: String

    public init(id: SleepCategoryID, name: String, symbol: String) {
        self.id = id
        self.name = name
        self.symbol = symbol
    }
}

// MARK: - 组合

public struct SleepMixItem: Codable, Hashable, Sendable, Identifiable {
    public let soundID: SleepSoundID
    public let volume: Float

    public var id: SleepSoundID { soundID }

    public init(soundID: SleepSoundID, volume: Float) {
        self.soundID = soundID
        self.volume = volume
    }
}

public struct SleepPreset: Identifiable, Codable, Hashable, Sendable {
    public let id: SleepPresetID
    public let name: String
    public let caption: String
    public let mix: [SleepMixItem]
    public let isCustom: Bool

    public init(id: SleepPresetID, name: String, caption: String,
                mix: [SleepMixItem], isCustom: Bool) {
        self.id = id
        self.name = name
        self.caption = caption
        self.mix = mix
        self.isCustom = isCustom
    }
}

// MARK: - 定时 / 状态

public enum SleepTimerState: Equatable, Sendable {
    case none
    case scheduled(minutes: Int, endsAt: Date)
    case fading(minutes: Int, startedAt: Date, endsAt: Date)

    public var isScheduled: Bool {
        if case .scheduled = self { return true }
        return false
    }

    public var isFading: Bool {
        if case .fading = self { return true }
        return false
    }

    public var minutes: Int? {
        switch self {
        case .none: return nil
        case .scheduled(let minutes, _): return minutes
        case .fading(let minutes, _, _): return minutes
        }
    }

    /// 当前阶段的绝对截止时刻：scheduled = 到点时刻；fading = 淡出结束时刻；none = nil。
    /// UI 倒计时/淡出进度只从这一个绝对时刻算（`SleepTimerRules.remainingSeconds(endsAt:now:)`），不存第二份剩余秒数。
    public var endsAt: Date? {
        switch self {
        case .none: return nil
        case .scheduled(_, let endsAt): return endsAt
        case .fading(_, _, let endsAt): return endsAt
        }
    }
}

public enum SleepPhase: String, Equatable, Sendable {
    case idle
    case preparing
    case playing
    case paused
    case retainedAfterTimer
}

public enum SleepLayerPhase: String, Equatable, Sendable {
    case preparing
    case playing
    case stopped
}

/// 一个活动层的展示态（`envelope`/`master` 属引擎内部，不暴露给 UI；避免 30Hz 刷新）。
public struct SleepLayerState: Equatable, Sendable, Identifiable {
    public let id: SleepSoundID
    public let level: Float
    public let phase: SleepLayerPhase

    public var isOn: Bool { phase == .preparing || phase == .playing }

    public init(id: SleepSoundID, level: Float, phase: SleepLayerPhase) {
        self.id = id
        self.level = level
        self.phase = phase
    }
}

// MARK: - 提示 / 资产

public enum SleepNoticeKind: String, Equatable, Sendable {
    case offline
    case sourceUnavailable
    case audioUnavailable
    case downloadFailed
    case downloadPartial
    case storage
}

public struct SleepNotice: Equatable, Sendable {
    public let kind: SleepNoticeKind
    public let message: String

    public init(kind: SleepNoticeKind, message: String) {
        self.kind = kind
        self.message = message
    }
}

public struct SleepAssetStatus: Equatable, Sendable {
    public let downloaded: Set<SleepSoundID>
    public let downloading: Set<SleepSoundID>
    public let downloadBytes: Int64
    public let cacheBytes: Int64

    public init(downloaded: Set<SleepSoundID> = [], downloading: Set<SleepSoundID> = [],
                downloadBytes: Int64 = 0, cacheBytes: Int64 = 0) {
        self.downloaded = downloaded
        self.downloading = downloading
        self.downloadBytes = downloadBytes
        self.cacheBytes = cacheBytes
    }

    public static let empty = SleepAssetStatus()
}

// MARK: - 快照（Feature 唯一状态投影）

public struct SleepSnapshot: Equatable, Sendable {
    public let categories: [SleepCategory]
    public let sounds: [SleepSound]
    public let builtInPresets: [SleepPreset]
    public let customPresets: [SleepPreset]
    /// 用户已打开的层（准备中/播放中；按目录顺序）；关闭中的层立即从 UI 消失，包络在引擎内收尾。
    public let layers: [SleepLayerState]
    /// 全部 84 条音量（0…1）；未开层也可先调（旧行为）。
    public let levels: [SleepSoundID: Float]
    public let phase: SleepPhase
    public let timer: SleepTimerState
    public let assets: SleepAssetStatus
    public let notice: SleepNotice?
    /// T80 在线钢琴层（与静态 84 条环境音隔离；唯一真值在引擎）。
    public let piano: SleepPianoState

    public init(categories: [SleepCategory], sounds: [SleepSound],
                builtInPresets: [SleepPreset], customPresets: [SleepPreset],
                layers: [SleepLayerState], levels: [SleepSoundID: Float],
                phase: SleepPhase, timer: SleepTimerState,
                assets: SleepAssetStatus, notice: SleepNotice?,
                piano: SleepPianoState = .inactive) {
        self.categories = categories
        self.sounds = sounds
        self.builtInPresets = builtInPresets
        self.customPresets = customPresets
        self.layers = layers
        self.levels = levels
        self.phase = phase
        self.timer = timer
        self.assets = assets
        self.notice = notice
        self.piano = piano
    }

    /// 自定义组合在前（新项在前），内置 6 套在后（旧版卡片顺序：自定义 → 内置）。
    public var allPresets: [SleepPreset] { customPresets + builtInPresets }

    public var activeLayerIDs: Set<SleepSoundID> { Set(layers.map(\.id)) }

    public func isOn(_ id: SleepSoundID) -> Bool {
        layers.contains { $0.id == id }
    }

    public func level(for id: SleepSoundID) -> Float {
        levels[id] ?? SleepPolicies.defaultLayerVolume
    }
}

// MARK: - 混音事件（平台 → 引擎）

public enum SleepMixerEvent: Equatable, Sendable {
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case routeLost
}
