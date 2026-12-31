import Foundation

public enum SettingKey: String, CaseIterable, Codable, Sendable {
    case appearance
    case lyricFont
    case recognizeSeconds
    /// T110：离开 App 时是否继续识曲并在实时活动小卡上显示（默认开；关掉则离开 App 时停止本轮）。
    case recognizeBackground
    case wifiOnlyDownload
    case backgroundDownload
    case iCloudBackup
    case lyricsCacheLimit
    case playbackCacheLimit
    case carAutoPlay
    case heartbeatOldShare
    case lyricOffsetBySong
    case lyricOffsetMs
    case playMode
    case quality
    case downloadFolderName
    case downloadFolderBookmark
    /// 下载完成通知开关（默认关；只有用户在设置页打开时才请求系统通知权限）。
    case downloadNotifications
}

public enum SettingValue: Equatable, Sendable {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case intMap([String: Int])
    case data(Data)
}

extension SettingValue: Codable {
    private enum Kind: String, Codable {
        case bool
        case int
        case double
        case string
        case intMap
        case data
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case bool
        case int
        case double
        case string
        case intMap
        case data
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .bool:
            self = .bool(try container.decode(Bool.self, forKey: .bool))
        case .int:
            self = .int(try container.decode(Int.self, forKey: .int))
        case .double:
            self = .double(try container.decode(Double.self, forKey: .double))
        case .string:
            self = .string(try container.decode(String.self, forKey: .string))
        case .intMap:
            self = .intMap(try container.decode([String: Int].self, forKey: .intMap))
        case .data:
            self = .data(try container.decode(Data.self, forKey: .data))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .bool(let value):
            try container.encode(Kind.bool, forKey: .kind)
            try container.encode(value, forKey: .bool)
        case .int(let value):
            try container.encode(Kind.int, forKey: .kind)
            try container.encode(value, forKey: .int)
        case .double(let value):
            try container.encode(Kind.double, forKey: .kind)
            try container.encode(value, forKey: .double)
        case .string(let value):
            try container.encode(Kind.string, forKey: .kind)
            try container.encode(value, forKey: .string)
        case .intMap(let value):
            try container.encode(Kind.intMap, forKey: .kind)
            try container.encode(value, forKey: .intMap)
        case .data(let value):
            try container.encode(Kind.data, forKey: .kind)
            try container.encode(value, forKey: .data)
        }
    }
}

public extension SettingValue {
    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var intValue: Int? {
        if case .int(let value) = self { return value }
        return nil
    }

    var doubleValue: Double? {
        switch self {
        case .double(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var intMapValue: [String: Int]? {
        if case .intMap(let value) = self { return value }
        return nil
    }

    var dataValue: Data? {
        if case .data(let value) = self { return value }
        return nil
    }
}

public enum SettingsPolicies {
    public static let recognizeSecondsChoices = [12, 15, 20]
    public static let lyricsCacheLimitRange = 50...1000
    public static let lyricsCacheLimitDefault = 200
    public static let playbackCacheLimitRange = 5...300
    public static let playbackCacheLimitDefault = 50
    public static let heartbeatOldShareRange = 0.0...0.6
    public static let heartbeatOldShareDefault = 1.0 / 3.0
    public static let playModes = ["singleLoop", "listLoop", "shuffle", "heartbeat"]
    public static let defaultPlayMode = "listLoop"
    public static let qualityLevels = ["128k", "320k", "lossless"]
    public static let defaultQuality = "lossless"
    public static let appearanceValues = ["system", "light", "dark"]
    public static let lyricFontValues = ["system", "large", "extraLarge"]
    public static let lyricsCacheLimitStep = 50
    public static let playbackCacheLimitStep = 5
    public static let heartbeatOldShareStep = 0.05
    public static let familiarityMinPer = 2

    public static func familiarityText(oldShare: Double) -> String {
        if oldShare <= 0.001 { return "全是新歌" }
        let per = max(familiarityMinPer, Int((1.0 / oldShare).rounded()))
        return "约 \(per) 首里 1 首旧"
    }

    public static func legacyKey(for key: SettingKey) -> String {
        switch key {
        case .appearance: return "appearance"
        case .lyricFont: return "lyrics_font"
        case .recognizeSeconds: return "rec_seconds"
        case .recognizeBackground: return "rec_background"
        case .wifiOnlyDownload: return "wifi_only"
        case .backgroundDownload: return "bg_download"
        case .iCloudBackup: return "icloud_backup"
        case .lyricsCacheLimit: return "lyrics_cache_limit"
        case .playbackCacheLimit: return "playback_cache_limit"
        case .carAutoPlay: return "car_auto_play"
        case .heartbeatOldShare: return "heartbeat_old_share"
        case .lyricOffsetBySong: return "lyric_offset_by_song"
        case .lyricOffsetMs: return "lyric_offset_ms"
        case .playMode: return "play_mode"
        case .quality: return "quality"
        case .downloadFolderName: return "download_folder_name"
        case .downloadFolderBookmark: return "download_folder_bookmark"
        case .downloadNotifications: return "download_notifications"
        }
    }

    public static func defaultValue(for key: SettingKey) -> SettingValue {
        switch key {
        case .appearance: return .string("system")
        case .lyricFont: return .string("system")
        case .recognizeSeconds: return .int(recognizeSecondsChoices[0])
        case .recognizeBackground: return .bool(true)
        case .wifiOnlyDownload: return .bool(true)
        case .backgroundDownload: return .bool(true)
        case .iCloudBackup: return .bool(false)
        case .lyricsCacheLimit: return .int(lyricsCacheLimitDefault)
        case .playbackCacheLimit: return .int(playbackCacheLimitDefault)
        case .carAutoPlay: return .bool(true)
        case .heartbeatOldShare: return .double(heartbeatOldShareDefault)
        case .lyricOffsetBySong: return .intMap([:])
        case .lyricOffsetMs: return .int(0)
        case .playMode: return .string(defaultPlayMode)
        case .quality: return .string(defaultQuality)
        case .downloadFolderName: return .string("")
        case .downloadFolderBookmark: return .data(Data())
        case .downloadNotifications: return .bool(false)
        }
    }

    public static func clamp(_ value: SettingValue, for key: SettingKey) -> SettingValue {
        switch (key, value) {
        case (.lyricsCacheLimit, .int(let raw)):
            return .int(min(max(raw, lyricsCacheLimitRange.lowerBound), lyricsCacheLimitRange.upperBound))
        case (.playbackCacheLimit, .int(let raw)):
            return .int(min(max(raw, playbackCacheLimitRange.lowerBound), playbackCacheLimitRange.upperBound))
        case (.recognizeSeconds, .int(let raw)):
            return .int(recognizeSecondsChoices.contains(raw) ? raw : recognizeSecondsChoices[0])
        case (.heartbeatOldShare, .double(let raw)):
            return .double(min(max(raw, heartbeatOldShareRange.lowerBound), heartbeatOldShareRange.upperBound))
        case (.appearance, .string(let raw)):
            return .string(appearanceValues.contains(raw) ? raw : "system")
        case (.lyricFont, .string(let raw)):
            return .string(lyricFontValues.contains(raw) ? raw : "system")
        case (.playMode, .string(let raw)):
            return .string(playModes.contains(raw) ? raw : defaultPlayMode)
        case (.quality, .string(let raw)):
            return .string(qualityLevels.contains(raw) ? raw : defaultQuality)
        default:
            return value
        }
    }
}
