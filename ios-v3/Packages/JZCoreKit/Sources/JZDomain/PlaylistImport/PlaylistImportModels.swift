import Foundation
import JZCore

/// 歌单导入（IMP）唯一落盘/领域模型：一份导入歌单的快照。
///
/// 落盘位置 `Data/ImportedPlaylists.json`（`JSONFileStore` 信封，`[ImportedPlaylist]`）。
/// 字段与旧版 `Documents/my_playlists.json` 的 `ImportedPlaylist` 1:1 对齐（见 `LegacyModels.swift` 的
/// `PlaylistSnapshot` alias），迁移/心动只读口继续用同一格式；**不新增第二套歌单模型**。
///
/// - `songs` 是快照：歌名/歌手/专辑/时长/封面/平台 ID 全在本地；详情/列表/播放只用它，零歌单请求。
/// - `importedAt`：新写入一律 **Unix 纪元秒**；旧迁移值在加载/迁移时由
///   `ImportRules.normalizedImportedAt` 从 2001 纪元秒归一（详见 `work/m8-6-playlist-import-audit.md` §3.3.2）。
public struct ImportedPlaylist: Codable, Equatable, Hashable, Sendable, Identifiable {
    /// 四家平台 rawValue（`qq`/`netease`/`kuwo`/`kugou`）；保留 String 以兼容旧 JSON 与 `Track.platform`。
    public var platform: String
    public var sourceID: String
    public var name: String
    public var creator: String
    /// 歌单头图原始地址（可为空串/nil；展示时走 `effectiveCoverURL`）。
    public var cover: String?
    public var songs: [Track]
    /// Unix 纪元秒；旧数据加载时已归一。
    public var importedAt: Double

    public init(platform: String, sourceID: String, name: String, creator: String,
                cover: String?, songs: [Track], importedAt: Double) {
        self.platform = platform
        self.sourceID = sourceID
        self.name = name
        self.creator = creator
        self.cover = cover
        self.songs = songs
        self.importedAt = importedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        platform = try container.decodeIfPresent(String.self, forKey: .platform) ?? ""
        sourceID = try container.decodeIfPresent(String.self, forKey: .sourceID) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        creator = try container.decodeIfPresent(String.self, forKey: .creator) ?? ""
        cover = try container.decodeIfPresent(String.self, forKey: .cover)
        songs = try container.decodeIfPresent([Track].self, forKey: .songs) ?? []
        importedAt = try container.decodeIfPresent(Double.self, forKey: .importedAt) ?? 0
    }

    // MARK: 读投影（不落盘）

    /// 与旧版 `Song.id` 同构：平台 raw + `_` + 歌单号；同平台同号重复导入 = 替换。
    public var id: String { "\(platform)_\(sourceID)" }

    public var platformValue: MusicPlatform? { MusicPlatform(rawValue: platform) }

    public var platformDisplayName: String {
        platformValue.map(ShareText.displayName) ?? platform
    }

    /// 展示投影：只保留四家在线平台，复用 `DownloadRecordCodec.displayTrack`（不另写 Song→显示映射）。
    /// 未知/`local` 平台行被跳过（不静默映射成 `.qq`）。
    public var displayTracks: [DisplayedTrack] {
        songs.compactMap { song in
            guard ImportRules.onlinePlatform(song.platform) != nil else { return nil }
            return DownloadRecordCodec.displayTrack(from: song)
        }
    }

    /// 歌单头图：优先歌单 `cover`，空则取首个有封面的曲目；统一 `ImagePolicy`（https/酷我旧图床归一）。
    public var effectiveCoverURL: String? {
        if let normalized = ImagePolicy.upgradedURLString(cover) { return normalized }
        for song in songs {
            if let normalized = ImagePolicy.upgradedURLString(song.picURL) { return normalized }
        }
        return nil
    }

    /// “N 首 · 平台显示名[ · 创建者]”。
    public var metaLine: String {
        PlaylistImportCopy.metaLine(songCount: songs.count,
                                    platformName: platformDisplayName,
                                    creator: creator)
    }

    /// Discover section / 列表轻量投影（不落盘、不是第二真值源）。
    public var summary: ImportedPlaylistSummary {
        ImportedPlaylistSummary(id: id, platform: platform, name: name, creator: creator,
                                coverURL: effectiveCoverURL, songCount: songs.count)
    }
}

/// 歌单摘要（Discover section 载荷 / 列表行用）；由 `ImportedPlaylist.summary` 生成。
public struct ImportedPlaylistSummary: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let platform: String
    public let name: String
    public let creator: String
    public let coverURL: String?
    public let songCount: Int

    public init(id: String, platform: String, name: String, creator: String,
                coverURL: String?, songCount: Int) {
        self.id = id
        self.platform = platform
        self.name = name
        self.creator = creator
        self.coverURL = coverURL
        self.songCount = songCount
    }

    public var platformValue: MusicPlatform? { MusicPlatform(rawValue: platform) }

    public var platformDisplayName: String {
        platformValue.map(ShareText.displayName) ?? platform
    }

    public var metaLine: String {
        PlaylistImportCopy.metaLine(songCount: songCount, platformName: platformDisplayName,
                                    creator: creator)
    }
}

// MARK: - 进度 / 结果 / 适配器草稿

public enum PlaylistImportStage: String, Codable, Sendable, Equatable {
    /// 抠链接/短链展开（尚未确定平台）。
    case resolvingLink
    /// 平台元信息/首包（QQ 单包也在此阶段完成后进 tracks）。
    case fetchingMetadata
    /// 翻页/补歌；`loaded` 为已取曲目数，`expected` 为平台自报总数（未知则 nil）。
    case fetchingTracks
    /// 正在原子写 `Data/ImportedPlaylists.json`。
    case saving
}

public struct PlaylistImportProgress: Equatable, Sendable {
    public let stage: PlaylistImportStage
    public let platform: MusicPlatform?
    public let loaded: Int
    public let expected: Int?

    public init(stage: PlaylistImportStage, platform: MusicPlatform? = nil,
                loaded: Int = 0, expected: Int? = nil) {
        self.stage = stage
        self.platform = platform
        self.loaded = loaded
        self.expected = expected
    }
}

/// 适配器返回的草稿（尚未盖 `importedAt` / 尚未入库）；引擎统一校验、去重、截断、替换。
public struct PlaylistImportDraft: Equatable, Sendable {
    public let platform: MusicPlatform
    /// 归一后的歌单号（酷狗 gcid 必须已换成数字 `specialid`）。
    public let sourceID: String
    public let name: String
    public let creator: String
    public let coverURL: String?
    public let songs: [Track]
    /// 平台自报总曲数（QQ songnum / 网易 trackCount / 酷我 total / 酷狗 total）；未知 nil。
    public let reportedTotal: Int?
    /// 是否触到上限/平台只给部分（引擎仍会按 `ImportPolicies.maxSongs` 再截一次）。
    public let truncated: Bool

    public init(platform: MusicPlatform, sourceID: String, name: String, creator: String,
                coverURL: String?, songs: [Track], reportedTotal: Int? = nil,
                truncated: Bool = false) {
        self.platform = platform
        self.sourceID = sourceID
        self.name = name
        self.creator = creator
        self.coverURL = coverURL
        self.songs = songs
        self.reportedTotal = reportedTotal
        self.truncated = truncated
    }
}

/// 导入成功结果：UI 用 `reportedTotal`/`truncated` 拼“只导入前 N 首/歌单显示 M 首”提示。
public struct PlaylistImportResult: Equatable, Sendable {
    public let playlist: ImportedPlaylist
    public let reportedTotal: Int?
    public let truncated: Bool

    public init(playlist: ImportedPlaylist, reportedTotal: Int? = nil, truncated: Bool = false) {
        self.playlist = playlist
        self.reportedTotal = reportedTotal
        self.truncated = truncated
    }

    public var importedCount: Int { playlist.songs.count }
}
