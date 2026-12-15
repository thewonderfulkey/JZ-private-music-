#!/usr/bin/env python3
"""G23 的考试：B 站展示身份/取流种子的违规写法必须红；合规写法/注释/字符串/逃逸必须绿。

红样本（逐条对应闸的五组规则）：
  R1 `MusicPlatform` 封闭：`case bilibili` / `case bili = "bilibili"` / 新增 `case bstation` /
     少了 case / `extension MusicPlatform { static let bilibili ... }` / 全仓 `MusicPlatform.bilibili` /
     别的枚举 `case bilibili`；
  R2 展示身份：B 站行 `platform: .kuwo` / `.netease` / `resolved.platform` / `row.platform`；
     `title/artists/album/coverURL` 取 resolved（4 条）、`duration: candidate.duration`、
     `id: candidate.trackID`、`id: TrackID(platform: MusicPlatform.kuwo.rawValue, ...)`；
     `displayIdentity(` / `withDisplay(` 回写助手；provider 实现里构造 `DisplayedTrack(`；
     `JZDomain/Playback` 与 `JZFeatures/Player` 构造 `DisplayedTrack(`；
     Feature 自造 B 站行 `DisplayedTrack(`（即使 `.local` 合规）；
  R3 取流种子：Feature 构造 `TrackSeed(` / `PlaybackTarget(` / `BiliSeedResolver(`；Network 构造
     `TrackSeed(`；Playback/Download 引擎直接构造 `TrackSeed(`；`PlaybackEngine`/`DownloadEngine`
     缺 `TrackSeedProviding`；`PlaybackTarget(display:)` 无 seed、`seed: nil`；
  R4 Feature 发现层：`resolvedRows` 进队列、`seedCache`、`visibleSongs`；
  R5 B 站 seed 文件：`lowercased()`、`folding(`、元数据 `singer.contains(`、`levenshtein(`、
     `title.lowercased().contains(...)`；
  逃逸：裸标记（无理由）/ 上一行标记（带理由）/ 字符串里的标记 / 块注释里的标记 / 其它闸标记仍红；
  R2 的 `.kuwo` 在 Feature 里同时触发 R2a+R2f（两类都报）；R1 的 `case bilibili` 只报 R1a 不重复。
绿样本：
  `Platform.swift` 现状 5 case；`DiscoverSourceIDs.bilibiliTrackPlatform`、`isBilibiliChartRow`、
  `case bilibiliChart`；`BiliChartRules.displayedTrack(for:)` 合规 B 站行（`.local` + 榜单字段）；
  非 B 站 `DisplayedTrack(`（酷我行 `.kuwo`）不误伤；`BiliSeedResolver`（provider 内 `TrackSeed(` +
  `IdentityEngine.singerMatches`）；`Stream.swift`（`TrackSeed`/`PlaybackTarget`/provider）；
  `PlaybackEngine`/`DownloadEngine` 带 provider + `PlaybackTarget(display:seed:)`；
  `SearchRescue` 的 `PlaybackTarget(display:)`；Feature 只读 `visible`/`rows`/`isBilibiliChartRow`；
  Home 只渲染 `DiscoverSectionDisplay`；`DemoDiscover` 的 `DemoBiliSeedProvider` + helper；
  注释/字符串/多行字符串里的同形词不误伤；同行 `// gate-g23-ok` + 理由（R1/R2a/R3a/R3e/R4/R5）绿。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g23_bili_identity_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g23_bili_identity.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
DISCOVER = f"{DOMAIN}/Discover"
PLAYBACK = f"{DOMAIN}/Playback"
DOWNLOAD = f"{DOMAIN}/Download"
STREAM_DOMAIN = f"{DOMAIN}/Stream"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
NET_DISCOVER = f"{NETWORK}/Discover"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
FEATURES_DISCOVER = f"{FEATURES}/Discover"
FEATURES_HOME = f"{FEATURES_DISCOVER}/Home"
FEATURES_DETAIL = f"{FEATURES_DISCOVER}/Detail"
FEATURES_PLAYER = f"{FEATURES}/Player"
APP = "ios-v3/App"

PLATFORM_FILE = f"{CORE}/Platform.swift"
EMPTY_PLATFORM = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"

    public var isOnline: Bool { self != .local }
}
"""

# ---------------------------------------------------------------------------
# R1 红样本
# ---------------------------------------------------------------------------

RED_PLATFORM_BILIBILI = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"
    case bilibili
}
"""

RED_PLATFORM_BILI_RAW = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"
    case bili = "bilibili"
}
"""

RED_PLATFORM_NEW_CASE = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"
    case bstation
}
"""

RED_PLATFORM_MISSING = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case kuwo
}
"""

RED_PLATFORM_EXTENSION = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"
}

extension MusicPlatform {
    static let bilibili = MusicPlatform.kuwo
}
"""

RED_MP_QUALIFIED = """import Foundation
import JZCore

enum Probe {
    static let platform = MusicPlatform.bilibili
}
"""

RED_CASE_BILI_OTHER = """import Foundation
import JZCore

enum ProbeSource {
    case bilibili
}
"""

# ---------------------------------------------------------------------------
# R2 红样本
# ---------------------------------------------------------------------------

RED_R2A_KUWO = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .kuwo
        )
    }
}
"""

RED_R2A_NETEASE = RED_R2A_KUWO.replace("platform: .kuwo", "platform: .netease")

RED_R2A_RESOLVED = RED_R2A_KUWO.replace("platform: .kuwo", "platform: resolved.platform")

RED_R2A_ROW = RED_R2A_KUWO.replace("platform: .kuwo", "platform: row.platform")

RED_R2B_DISPLAY_FIELDS = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem, resolved: DisplayedTrack) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: resolved.title,
            artists: resolved.artists,
            album: resolved.album,
            duration: 0,
            coverURL: resolved.coverURL,
            platform: .local
        )
    }
}
"""

RED_R2B_DURATION = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem, candidate: TrackSeed) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: candidate.duration,
            coverURL: item.coverURL,
            platform: .local
        )
    }
}
"""

RED_R2B_ID_CANDIDATE = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem, candidate: TrackSeed) -> DisplayedTrack {
        DisplayedTrack(
            id: candidate.trackID,
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .local
        )
    }
}
"""

RED_R2B_ID_KUWO = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .local
        )
    }
}
"""

RED_R2C_DISPLAY_IDENTITY = """import Foundation
import JZCore

enum BiliDisplayProbe {
    static func displayIdentity(_ resolved: DisplayedTrack, for item: BiliChartItem) -> DisplayedTrack {
        resolved
    }
}
"""

RED_R2C_WITH_DISPLAY = """import Foundation
import JZCore

enum BiliDisplayProbe {
    static func row(_ item: BiliChartItem, resolved: DisplayedTrack) -> DisplayedTrack {
        let row = item.withDisplay(resolved)
        return row
    }
}
"""

RED_R2D_PROVIDER_ROW = """import Foundation
import JZCore

struct BiliSeedResolverProbe: TrackSeedProviding {
    func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure> {
        let row = DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: display.id.raw),
            title: display.title,
            artists: display.artists,
            album: display.album,
            duration: display.duration,
            coverURL: display.coverURL,
            platform: .local
        )
        return .failure(.unknown("probe"))
    }
}
"""

RED_R2E_PLAYBACK_ROW = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(display: DisplayedTrack, seed: TrackSeed) -> PlaybackTarget {
        PlaybackTarget(
            display: DisplayedTrack(id: seed.trackID, title: seed.title, artists: seed.artists,
                                    album: seed.album, duration: seed.duration,
                                    coverURL: seed.coverURL, platform: seed.platform),
            seed: seed
        )
    }
}
"""

RED_R2E_PLAYER_ROW = """import Foundation
import JZCore

final class PlayerModelProbe {
    let seed: TrackSeed
    init(seed: TrackSeed) { self.seed = seed }

    var display: DisplayedTrack {
        DisplayedTrack(id: seed.trackID, title: seed.title, artists: seed.artists,
                       album: seed.album, duration: seed.duration,
                       coverURL: seed.coverURL, platform: seed.platform)
    }
}
"""

RED_R2F_FEATURES_ROW = """import SwiftUI
import JZCore

struct BiliChartScreenProbe: View {
    let item: BiliChartItem
    var body: some View {
        let row = DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .local
        )
        Text(row.title)
    }
}
"""

# Feature 里用 .kuwo 冒充：同时触发 R2a + R2f。
RED_R2A_R2F_FEATURES_KUWO = """import SwiftUI
import JZCore

struct BiliChartScreenProbe: View {
    let item: BiliChartItem
    var body: some View {
        let row = DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .kuwo
        )
        Text(row.title)
    }
}
"""

# ---------------------------------------------------------------------------
# R3 红样本
# ---------------------------------------------------------------------------

RED_R3A_FEATURE_SEED = """import Foundation
import JZCore

final class PlayerModelProbe {
    func seed(for track: DisplayedTrack) -> TrackSeed {
        TrackSeed(platform: .kuwo, platformID: "1", title: track.title,
                  artists: track.artists, album: track.album, duration: 0, coverURL: nil)
    }
}
"""

RED_R3A_FEATURE_TARGET = """import Foundation
import JZCore

final class PlayerModelProbe {
    func target(track: DisplayedTrack, seed: TrackSeed) -> PlaybackTarget {
        PlaybackTarget(display: track, seed: seed)
    }
}
"""

RED_R3A_FEATURE_RESOLVER = """import Foundation
import JZCore

final class PlayerModelProbe {
    func resolver() -> BiliSeedResolver {
        BiliSeedResolver()
    }
}
"""

RED_R3A_FEATURE_RESOLVER_LONG = """import Foundation
import JZCore

final class PlayerModelProbe {
    func resolver() -> BilibiliSeedResolver {
        BilibiliSeedResolver()
    }
}
"""

RED_R3B_NETWORK_SEED = """import Foundation
import JZCore

struct BiliDiscoverAdapterProbe {
    func seed() -> TrackSeed {
        TrackSeed(platform: .kuwo, platformID: "1", title: "x",
                  artists: [], album: "", duration: 0, coverURL: nil)
    }
}
"""

RED_R3C_PLAYBACK_SEED = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(display: DisplayedTrack) -> PlaybackTarget {
        let seed = TrackSeed(display: display)
        return PlaybackTarget(display: display, seed: seed)
    }
}
"""

RED_R3C_DOWNLOAD_SEED = """import Foundation
import JZCore

actor DownloadEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(item: DownloadItem) -> PlaybackTarget {
        let seed = TrackSeed(display: item.track)
        return PlaybackTarget(display: item.track, seed: seed)
    }
}
"""

RED_R3D_PLAYBACK_NO_PROVIDER = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    func target(display: DisplayedTrack, seed: TrackSeed) -> PlaybackTarget {
        PlaybackTarget(display: display, seed: seed)
    }
}
"""

RED_R3D_DOWNLOAD_NO_PROVIDER = """import Foundation
import JZCore

actor DownloadEngineProbe {
    func target(item: DownloadItem, seed: TrackSeed) -> PlaybackTarget {
        PlaybackTarget(display: item.track, seed: seed)
    }
}
"""

RED_R3E_PLAYBACK_NO_SEED = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(display: DisplayedTrack) -> PlaybackTarget {
        PlaybackTarget(display: display)
    }
}
"""

RED_R3E_DOWNLOAD_NO_SEED = """import Foundation
import JZCore

actor DownloadEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(item: DownloadItem) -> PlaybackTarget {
        PlaybackTarget(display: item.track)
    }
}
"""

RED_R3E_SEED_NIL = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(display: DisplayedTrack) -> PlaybackTarget {
        PlaybackTarget(display: display, seed: nil)
    }
}
"""

# ---------------------------------------------------------------------------
# R4 红样本
# ---------------------------------------------------------------------------

RED_R4_RESOLVED_ROWS = """import Foundation
import JZCore

final class BiliChartModelProbe {
    var resolvedRows: [DisplayedTrack] = []

    func tap(_ id: TrackID, player: PlayerModel) async {
        await player.play(from: resolvedRows, tapped: id, origin: .chart)
    }
}
"""

RED_R4_SEED_CACHE = """import Foundation
import JZCore

final class BiliChartModelProbe {
    var seedCache: [String: TrackSeed] = [:]
}
"""

RED_R4_VISIBLE_SONGS = """import Foundation
import JZCore

final class BiliChartModelProbe {
    func tap(_ id: TrackID, rows: [DisplayedTrack], player: PlayerModel) async {
        let visibleSongs = rows
        await player.play(from: visibleSongs, tapped: id, origin: .chart)
    }
}
"""

# ---------------------------------------------------------------------------
# R5 红样本
# ---------------------------------------------------------------------------

RED_R5_LOWERCASED = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func key(_ seed: TrackSeed) -> String {
        seed.title.lowercased()
    }
}
"""

RED_R5_META_CONTAINS = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func sameSinger(_ seed: TrackSeed, _ candidate: TrackSeed) -> Bool {
        candidate.singer.contains(seed.singer)
    }
}
"""

RED_R5_LEVENSHTEIN = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func score(_ a: String, _ b: String) -> Int {
        levenshtein(a, b)
    }
}
"""

RED_R5_FOLDING = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func fold(_ candidate: TrackSeed) -> String {
        candidate.title.folding(options: .diacriticInsensitive, locale: nil)
    }
}
"""

RED_R5_COMBINED = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func matches(_ seed: TrackSeed, _ candidate: TrackSeed) -> Bool {
        seed.title.lowercased().contains(candidate.title.lowercased())
    }
}
"""

# ---------------------------------------------------------------------------
# 逃逸红样本
# ---------------------------------------------------------------------------

RED_ESCAPE_NO_REASON_PLATFORM = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"
    case bilibili // gate-g23-ok
}
"""

RED_ESCAPE_PREV_LINE_R2A = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            // gate-g23-ok 上一行写标记（带理由）不算逃逸
            platform: .kuwo
        )
    }
}
"""

RED_ESCAPE_IN_STRING_R4 = """import Foundation
import JZCore

final class BiliChartModelProbe {
    let note = "// gate-g23-ok 理由写在字符串里不算逃逸"; var seedCache: [String: TrackSeed] = [:]
}
"""

RED_ESCAPE_IN_BLOCK_COMMENT_R4 = """import Foundation
import JZCore

final class BiliChartModelProbe {
    /* // gate-g23-ok 理由写在块注释里不算逃逸 */ var seedCache: [String: TrackSeed] = [:]
}
"""

RED_ESCAPE_OTHER_GATE_R2A = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .kuwo // gate-g02-ok 其它闸的逃逸不放行 G23
        )
    }
}
"""

RED_ESCAPE_NO_REASON_R5 = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func sameSinger(_ seed: TrackSeed, _ candidate: TrackSeed) -> Bool {
        candidate.singer.contains(seed.singer) // gate-g23-ok
    }
}
"""

# ---------------------------------------------------------------------------
# 绿样本
# ---------------------------------------------------------------------------

GREEN_PLATFORM = EMPTY_PLATFORM

GREEN_BILI_RULES_ROW = """import Foundation
import JZCore

enum BiliChartRules {
    static func displayedTrack(for item: BiliChartItem) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .local
        )
    }
}
"""

GREEN_DISCOVER_RULES_NON_BILI = """import Foundation
import JZCore

enum KuwoChartParserProbe {
    static func track(_ rid: String, _ name: String, _ artist: String) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: rid),
            title: name,
            artists: [artist],
            album: "",
            duration: 0,
            coverURL: nil,
            platform: .kuwo
        )
    }
}
"""

GREEN_BILI_SEED_RESOLVER = """import Foundation
import JZCore

struct BiliSeedResolver: TrackSeedProviding {
    func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure> {
        let expected = RecordingRef(title: display.title, artists: display.artists,
                                    album: display.album, duration: nil)
        let candidate = RecordingRef(title: "x", artists: ["y"], album: "", duration: nil)
        if IdentityEngine.singerMatches(display.artists, candidate.artists) {
            return .success(TrackSeed(platform: .kuwo, platformID: "1", title: display.title,
                                      artists: display.artists, album: display.album,
                                      duration: 0, coverURL: display.coverURL))
        }
        return .failure(.unknown("bili-seed-unresolved"))
    }
}
"""

GREEN_STREAM_CORE = """import Foundation

public struct TrackSeed {
    public init(platform: MusicPlatform, platformID: String, title: String,
                artists: [String], album: String, duration: TimeInterval,
                coverURL: String?) {}
    public init(display: DisplayedTrack) {
        self.init(platform: display.platform, platformID: display.id.raw,
                  title: display.title, artists: display.artists, album: display.album,
                  duration: display.duration, coverURL: display.coverURL)
    }
}

public protocol TrackSeedProviding: Sendable {
    func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure>
}

public struct IdentityTrackSeedProvider: TrackSeedProviding {
    public init() {}
    public func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure> {
        .success(TrackSeed(display: display))
    }
}

public struct PlaybackTarget {
    public let display: DisplayedTrack
    public let seed: TrackSeed
    public init(display: DisplayedTrack, seed: TrackSeed? = nil) {
        self.display = display
        self.seed = seed ?? TrackSeed(display: display)
    }
}
"""

GREEN_PLAYBACK_ENGINE = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    private let seeds: any TrackSeedProviding
    private let streams: any StreamServing

    init(seeds: any TrackSeedProviding, streams: any StreamServing) {
        self.seeds = seeds
        self.streams = streams
    }

    func resolve(display: DisplayedTrack) async -> StreamResolution {
        switch await seeds.seed(for: display, before: Deadline.after(1)) {
        case .failure(let failure):
            return .failed(failure)
        case .success(let seed):
            return await streams.resolve(PlaybackTarget(display: display, seed: seed),
                                         intent: .userTap, before: Deadline.after(1))
        }
    }
}
"""

GREEN_DOWNLOAD_ENGINE = """import Foundation
import JZCore

actor DownloadEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(item: DownloadItem) async -> PlaybackTarget? {
        let deadline = Deadline.after(1)
        switch await seeds.seed(for: item.track, before: deadline) {
        case .failure:
            return nil
        case .success(let seed):
            return PlaybackTarget(display: item.track, seed: seed)
        }
    }
}
"""

GREEN_SEARCH_RESCUE = """import Foundation
import JZCore

struct SearchRescueProbe {
    func rescueTargets(for seed: TrackSeed, songs: [DisplayedTrack]) async -> [PlaybackTarget] {
        var out: [PlaybackTarget] = []
        for song in songs {
            out.append(PlaybackTarget(display: song))
        }
        return out
    }
}
"""

GREEN_FEATURES_SCREEN = """import SwiftUI
import JZCore

struct BiliChartScreenProbe: View {
    let rows: [DisplayedTrack]
    let player: PlayerModel
    var body: some View {
        let visible = rows.filter { row in
            row.isBilibiliChartRow || row.artistLine.contains("x")
        }
        ForEach(visible) { row in
            Text(row.isBilibiliChartRow ? "B站" : row.artistLine)
        }
    }

    func tap(_ id: TrackID, visible: [DisplayedTrack]) async {
        await player.play(from: visible, tapped: id, origin: .chart)
    }
}
"""

GREEN_PLAYER_MODEL = """import Foundation
import JZCore

final class PlayerModelProbe {
    var current: DisplayedTrack?
    var queue: [DisplayedTrack] = []

    func play(from visible: [DisplayedTrack], tapped: TrackID, origin: QueueOrigin) async {}
}
"""

GREEN_HOME_BANNER = """import SwiftUI
import JZCore

struct BannerViewProbe: View {
    let display: DiscoverSectionDisplay
    var body: some View {
        switch display {
        case .skeleton:
            BannerSkeleton()
        case .content(let notice):
            BannerCard(notice: notice)
        case .failure(let reason):
            Text(reason)
        default:
            EmptyView()
        }
    }
}
"""

GREEN_APP_DEMO = """import Foundation
import JZCore
import JZDomain

struct DemoBiliSeedProvider: TrackSeedProviding {
    func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure> {
        .success(TrackSeed(display: display))
    }
}

enum DemoBiliRows {
    static func rows(from items: [BiliChartItem]) -> [DisplayedTrack] {
        items.map { BiliChartRules.displayedTrack(for: $0) }
    }
}
"""

GREEN_POLICIES_AND_MODELS = """import Foundation
import JZCore

public enum DiscoverSourceIDsProbe {
    public static let bilibiliTrackPlatform = "bilibili"
}

public extension DisplayedTrack {
    var isBilibiliChartRow: Bool {
        id.platform == DiscoverSourceIDsProbe.bilibiliTrackPlatform
    }
}

public enum DiscoverSectionIDProbe: String, CaseIterable {
    case banner
    case bilibiliChart
}

public enum BiliChartKindProbe: Int, CaseIterable {
    case hot = 1
    case creation = 3
}

public enum BiliChartItemProbe {
    case bilibiliChart
}
"""

# R1–R4 的同形词只出现在注释与字符串里：不能误伤。
GREEN_COMMENTS_AND_STRINGS = """import Foundation
import JZCore

// 注释里出现这些词不误伤：case bilibili、MusicPlatform.bilibili、platform: .kuwo、
// displayIdentity、resolved.title、seed.title.lowercased().contains、resolvedRows。
/*
  DisplayedTrack(title: resolved.title, platform: .kuwo)、TrackSeed(display:)、
  PlaybackTarget(display: display, seed: nil)、verify() 都只写在注释里。
*/
enum BiliSeedRulesNote {
    static let tags = [
        "case bilibili",
        "MusicPlatform.bilibili",
        "platform: .kuwo",
        "displayIdentity",
        "DisplayedTrack(title: resolved.title, platform: .kuwo)",
        "TrackSeed(platform: .kuwo, platformID: \\"1\\")",
        "resolvedRows",
        "seed.title.lowercased().contains(candidate.title.lowercased())"
    ]
    static let multiline = \"\"\"
    case bilibili / platform: .kuwo / displayIdentity / resolved.title / resolvedRows
    \"\"\"
    static let copy = "B站"
}
"""

# 同行 // gate-g23-ok + 理由：R1/R2a/R3a/R3e/R4/R5 各一条。
GREEN_ESCAPE_PLATFORM = """public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    case local = "local"
    case bilibili // gate-g23-ok 验收探针，S2 收口删除
}
"""

GREEN_ESCAPE_R2A = """import Foundation
import JZCore

enum BiliChartRulesProbe {
    static func row(_ item: BiliChartItem) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: [item.singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .kuwo // gate-g23-ok 验收探针，S2 收口删除
        )
    }
}
"""

GREEN_ESCAPE_R3A = """import Foundation
import JZCore

final class PlayerModelProbe {
    func seed(for track: DisplayedTrack) -> TrackSeed {
        TrackSeed(platform: .kuwo, platformID: "1", title: track.title, artists: track.artists, album: track.album, duration: 0, coverURL: nil) // gate-g23-ok 验收探针，S2 收口删除
    }
}
"""

GREEN_ESCAPE_R3E = """import Foundation
import JZCore

actor PlaybackEngineProbe {
    private let seeds: any TrackSeedProviding
    init(seeds: any TrackSeedProviding) { self.seeds = seeds }

    func target(display: DisplayedTrack) -> PlaybackTarget {
        PlaybackTarget(display: display, seed: nil) // gate-g23-ok 验收探针，S2 收口删除
    }
}
"""

GREEN_ESCAPE_R4 = """import Foundation
import JZCore

final class BiliChartModelProbe {
    var seedCache: [String: TrackSeed] = [:] // gate-g23-ok 验收探针，S2 收口删除
}
"""

GREEN_ESCAPE_R5 = """import Foundation
import JZCore

enum BiliSeedPoliciesProbe {
    static func sameSinger(_ seed: TrackSeed, _ candidate: TrackSeed) -> Bool {
        candidate.singer.contains(seed.singer) // gate-g23-ok 验收探针，S2 收口删除
    }
}
"""


# ---------------------------------------------------------------------------
# 运行器
# ---------------------------------------------------------------------------

def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _line_of(text: str, needle: str) -> int:
    return text.count("\n", 0, text.index(needle)) + 1


def _at(rel: str, sample: str, needle: str) -> str:
    """期望的 `path:line: [G23]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G23]"


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:800]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:800]}")
        if expect_count is not None:
            actual = out.count(": [G23]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:800]}")


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None) -> None:
    _check_red_tree(failures, name, {rel: sample}, list(needles), expect_count)


def _check_green_tree(failures: list[str], name: str, files: dict[str, str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:800]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    _check_green_tree(failures, name, {rel: sample})


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ================= R1：MusicPlatform 封闭 =================
    rel = PLATFORM_FILE
    _check_red(
        failures, "R1CaseBilibili", rel, RED_PLATFORM_BILIBILI,
        _at(rel, RED_PLATFORM_BILIBILI, "case bilibili"), "MusicPlatform", "bilibili",
        "FR-HOME-009", "gate-g23-ok", expect_count=1,
    )
    _check_red(
        failures, "R1CaseBiliRaw", rel, RED_PLATFORM_BILI_RAW,
        _at(rel, RED_PLATFORM_BILI_RAW, "case bili = "), "MusicPlatform",
        expect_count=1,
    )
    _check_red(
        failures, "R1NewCase", rel, RED_PLATFORM_NEW_CASE,
        _at(rel, RED_PLATFORM_NEW_CASE, "case bstation"), "bstation", "FR-HOME-009",
        expect_count=1,
    )
    _check_red(
        failures, "R1MissingCase", rel, RED_PLATFORM_MISSING,
        _at(rel, RED_PLATFORM_MISSING, "enum MusicPlatform"), "少了 case", "qq",
        expect_count=1,
    )
    _check_red(
        failures, "R1ExtensionBilibili", rel, RED_PLATFORM_EXTENSION,
        _at(rel, RED_PLATFORM_EXTENSION, "static let bilibili"), "bilibili",
        expect_count=1,
    )
    rel = f"{DISCOVER}/Probe.swift"
    _check_red(
        failures, "R1QualifiedBilibili", rel, RED_MP_QUALIFIED,
        _at(rel, RED_MP_QUALIFIED, "MusicPlatform.bilibili"), "MusicPlatform.bilibili",
        expect_count=1,
    )
    _check_red(
        failures, "R1OtherEnumCaseBilibili", rel, RED_CASE_BILI_OTHER,
        _at(rel, RED_CASE_BILI_OTHER, "case bilibili"), "case bilibili",
        expect_count=1,
    )

    # ================= R2：B 站展示身份 =================
    rel = f"{DISCOVER}/BiliSeedRules.swift"
    _check_red(
        failures, "R2aKuwo", rel, RED_R2A_KUWO,
        _at(rel, RED_R2A_KUWO, "platform: .kuwo"), ".local", "FR-HOME-009", "gate-g23-ok",
        expect_count=1,
    )
    _check_red(
        failures, "R2aNetease", rel, RED_R2A_NETEASE,
        _at(rel, RED_R2A_NETEASE, "platform: .netease"), ".local",
        expect_count=1,
    )
    _check_red(
        failures, "R2aResolvedPlatform", rel, RED_R2A_RESOLVED,
        _at(rel, RED_R2A_RESOLVED, "platform: resolved.platform"), ".local",
        expect_count=1,
    )
    _check_red(
        failures, "R2aRowPlatform", rel, RED_R2A_ROW,
        _at(rel, RED_R2A_ROW, "platform: row.platform"), ".local",
        expect_count=1,
    )
    _check_red(
        failures, "R2bDisplayFields", rel, RED_R2B_DISPLAY_FIELDS,
        _at(rel, RED_R2B_DISPLAY_FIELDS, "title: resolved.title"),
        _at(rel, RED_R2B_DISPLAY_FIELDS, "artists: resolved.artists"),
        _at(rel, RED_R2B_DISPLAY_FIELDS, "album: resolved.album"),
        _at(rel, RED_R2B_DISPLAY_FIELDS, "coverURL: resolved.coverURL"),
        "FR-HOME-009", "TrackSeed", expect_count=4,
    )
    _check_red(
        failures, "R2bDurationCandidate", rel, RED_R2B_DURATION,
        _at(rel, RED_R2B_DURATION, "duration: candidate.duration"), "duration",
        expect_count=1,
    )
    _check_red(
        failures, "R2bIdCandidate", rel, RED_R2B_ID_CANDIDATE,
        _at(rel, RED_R2B_ID_CANDIDATE, "id: candidate.trackID"), "id", "bilibili",
        expect_count=1,
    )
    _check_red(
        failures, "R2bIdKuwo", rel, RED_R2B_ID_KUWO,
        _at(rel, RED_R2B_ID_KUWO, "id: TrackID(platform: MusicPlatform.kuwo.rawValue"),
        "bilibili", "id", expect_count=1,
    )
    _check_red(
        failures, "R2cDisplayIdentity", rel, RED_R2C_DISPLAY_IDENTITY,
        _at(rel, RED_R2C_DISPLAY_IDENTITY, "static func displayIdentity"), "displayIdentity",
        "FR-HOME-009", expect_count=1,
    )
    _check_red(
        failures, "R2cWithDisplay", rel, RED_R2C_WITH_DISPLAY,
        _at(rel, RED_R2C_WITH_DISPLAY, "item.withDisplay"), "withDisplay",
        expect_count=1,
    )
    rel = f"{DISCOVER}/BiliSeedResolver.swift"
    _check_red(
        failures, "R2dProviderRow", rel, RED_R2D_PROVIDER_ROW,
        _at(rel, RED_R2D_PROVIDER_ROW, "let row = DisplayedTrack("),
        "TrackSeedProviding", "DisplayedTrack", expect_count=1,
    )
    rel = f"{PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R2ePlaybackRow", rel, RED_R2E_PLAYBACK_ROW,
        _at(rel, RED_R2E_PLAYBACK_ROW, "display: DisplayedTrack("),
        "播放", "DisplayedTrack", expect_count=1,
    )
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "R2ePlayerRow", rel, RED_R2E_PLAYER_ROW,
        _at(rel, RED_R2E_PLAYER_ROW, "DisplayedTrack(id: seed.trackID"),
        "DisplayedTrack", expect_count=1,
    )
    rel = f"{FEATURES_DETAIL}/BiliChartScreen.swift"
    _check_red(
        failures, "R2fFeaturesRow", rel, RED_R2F_FEATURES_ROW,
        _at(rel, RED_R2F_FEATURES_ROW, "let row = DisplayedTrack("),
        "BiliRowRules.track", "FR-HOME-009", expect_count=1,
    )
    _check_red(
        failures, "R2aR2fFeaturesKuwo", rel, RED_R2A_R2F_FEATURES_KUWO,
        _at(rel, RED_R2A_R2F_FEATURES_KUWO, "platform: .kuwo"),
        _at(rel, RED_R2A_R2F_FEATURES_KUWO, "let row = DisplayedTrack("),
        ".local", "BiliRowRules.track", expect_count=2,
    )

    # ================= R3：取流种子唯一入口 =================
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "R3aFeatureTrackSeed", rel, RED_R3A_FEATURE_SEED,
        _at(rel, RED_R3A_FEATURE_SEED, "TrackSeed(platform: .kuwo"),
        "JZFeatures", "TrackSeedProviding", "FR-HOME-009", expect_count=1,
    )
    _check_red(
        failures, "R3aFeaturePlaybackTarget", rel, RED_R3A_FEATURE_TARGET,
        _at(rel, RED_R3A_FEATURE_TARGET, "PlaybackTarget(display: track"),
        "JZFeatures", "PlaybackTarget(display:seed:)", expect_count=1,
    )
    _check_red(
        failures, "R3aFeatureResolver", rel, RED_R3A_FEATURE_RESOLVER,
        _at(rel, RED_R3A_FEATURE_RESOLVER, "BiliSeedResolver()"),
        "JZFeatures", "BiliSeedResolver", expect_count=1,
    )
    _check_red(
        failures, "R3aFeatureResolverLongName", rel, RED_R3A_FEATURE_RESOLVER_LONG,
        _at(rel, RED_R3A_FEATURE_RESOLVER_LONG, "BilibiliSeedResolver()"),
        "JZFeatures", "BilibiliSeedResolver", expect_count=1,
    )
    rel = f"{NET_DISCOVER}/BiliDiscoverAdapter.swift"
    _check_red(
        failures, "R3bNetworkTrackSeed", rel, RED_R3B_NETWORK_SEED,
        _at(rel, RED_R3B_NETWORK_SEED, "TrackSeed(platform: .kuwo"),
        "JZNetwork", "TrackSeed", expect_count=1,
    )
    rel = f"{PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R3cPlaybackTrackSeed", rel, RED_R3C_PLAYBACK_SEED,
        _at(rel, RED_R3C_PLAYBACK_SEED, "let seed = TrackSeed(display: display)"),
        "TrackSeed(", "TrackSeedProviding", expect_count=1,
    )
    rel = f"{DOWNLOAD}/DownloadEngine.swift"
    _check_red(
        failures, "R3cDownloadTrackSeed", rel, RED_R3C_DOWNLOAD_SEED,
        _at(rel, RED_R3C_DOWNLOAD_SEED, "let seed = TrackSeed(display: item.track)"),
        "TrackSeed(", "TrackSeedProviding", expect_count=1,
    )
    rel = f"{PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R3dPlaybackNoProvider", rel, RED_R3D_PLAYBACK_NO_PROVIDER,
        _at(rel, RED_R3D_PLAYBACK_NO_PROVIDER, "import Foundation"),
        "TrackSeedProviding", "注入", expect_count=1,
    )
    rel = f"{DOWNLOAD}/DownloadEngine.swift"
    _check_red(
        failures, "R3dDownloadNoProvider", rel, RED_R3D_DOWNLOAD_NO_PROVIDER,
        _at(rel, RED_R3D_DOWNLOAD_NO_PROVIDER, "import Foundation"),
        "TrackSeedProviding", "注入", expect_count=1,
    )
    rel = f"{PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R3ePlaybackNoSeed", rel, RED_R3E_PLAYBACK_NO_SEED,
        _at(rel, RED_R3E_PLAYBACK_NO_SEED, "PlaybackTarget(display: display)"),
        "seed:", "TrackSeedProviding", expect_count=1,
    )
    rel = f"{DOWNLOAD}/DownloadEngine.swift"
    _check_red(
        failures, "R3eDownloadNoSeed", rel, RED_R3E_DOWNLOAD_NO_SEED,
        _at(rel, RED_R3E_DOWNLOAD_NO_SEED, "PlaybackTarget(display: item.track)"),
        "seed:", expect_count=1,
    )
    rel = f"{PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R3eSeedNil", rel, RED_R3E_SEED_NIL,
        _at(rel, RED_R3E_SEED_NIL, "PlaybackTarget(display: display, seed: nil)"),
        "seed: nil", "TrackSeed(display:)", expect_count=1,
    )

    # ================= R4：Feature 发现层 =================
    rel = f"{FEATURES_DETAIL}/BiliChartModel.swift"
    _check_red(
        failures, "R4ResolvedRows", rel, RED_R4_RESOLVED_ROWS,
        _at(rel, RED_R4_RESOLVED_ROWS, "var resolvedRows"),
        _at(rel, RED_R4_RESOLVED_ROWS, "from: resolvedRows"),
        "Feature 发现层", "FR-HOME-009", "FR-HOME-007", expect_count=2,
    )
    _check_red(
        failures, "R4SeedCache", rel, RED_R4_SEED_CACHE,
        _at(rel, RED_R4_SEED_CACHE, "var seedCache"), "seedCache",
        expect_count=1,
    )
    _check_red(
        failures, "R4VisibleSongs", rel, RED_R4_VISIBLE_SONGS,
        _at(rel, RED_R4_VISIBLE_SONGS, "let visibleSongs"),
        _at(rel, RED_R4_VISIBLE_SONGS, "from: visibleSongs"),
        "visibleSongs", expect_count=2,
    )

    # ================= R5：B 站 seed 身份判定 =================
    rel = f"{POLICIES}/BiliSeedPolicies.swift"
    _check_red(
        failures, "R5Lowercased", rel, RED_R5_LOWERCASED,
        _at(rel, RED_R5_LOWERCASED, "seed.title.lowercased()"), "lowercased",
        "IdentityEngine", expect_count=1,
    )
    _check_red(
        failures, "R5MetaContains", rel, RED_R5_META_CONTAINS,
        _at(rel, RED_R5_META_CONTAINS, "candidate.singer.contains(seed.singer)"),
        "contains(", "IdentityEngine", expect_count=1,
    )
    _check_red(
        failures, "R5Levenshtein", rel, RED_R5_LEVENSHTEIN,
        _at(rel, RED_R5_LEVENSHTEIN, "levenshtein(a, b)"), "levenshtein",
        expect_count=1,
    )
    _check_red(
        failures, "R5Folding", rel, RED_R5_FOLDING,
        _at(rel, RED_R5_FOLDING, "candidate.title.folding("), "folding",
        expect_count=1,
    )
    _check_red(
        failures, "R5Combined", rel, RED_R5_COMBINED,
        _at(rel, RED_R5_COMBINED, "seed.title.lowercased().contains"),
        "lowercased", "contains(", expect_count=3,
    )

    # ================= 逃逸：裸标记 / 上一行 / 字符串 / 块注释 / 其它闸 =================
    rel = PLATFORM_FILE
    _check_red(
        failures, "EscapeNoReasonPlatform", rel, RED_ESCAPE_NO_REASON_PLATFORM,
        _at(rel, RED_ESCAPE_NO_REASON_PLATFORM, "case bilibili"),
        "MusicPlatform", expect_count=1,
    )
    rel = f"{DISCOVER}/BiliSeedRules.swift"
    _check_red(
        failures, "EscapePrevLineR2a", rel, RED_ESCAPE_PREV_LINE_R2A,
        _at(rel, RED_ESCAPE_PREV_LINE_R2A, "platform: .kuwo"), ".local",
        expect_count=1,
    )
    rel = f"{FEATURES_DETAIL}/BiliChartModel.swift"
    _check_red(
        failures, "EscapeInStringR4", rel, RED_ESCAPE_IN_STRING_R4,
        _at(rel, RED_ESCAPE_IN_STRING_R4, "seedCache"), "seedCache",
        expect_count=1,
    )
    _check_red(
        failures, "EscapeInBlockCommentR4", rel, RED_ESCAPE_IN_BLOCK_COMMENT_R4,
        _at(rel, RED_ESCAPE_IN_BLOCK_COMMENT_R4, "seedCache"), "seedCache",
        expect_count=1,
    )
    rel = f"{DISCOVER}/BiliSeedRules.swift"
    _check_red(
        failures, "EscapeOtherGateR2a", rel, RED_ESCAPE_OTHER_GATE_R2A,
        _at(rel, RED_ESCAPE_OTHER_GATE_R2A, "platform: .kuwo"), ".local",
        expect_count=1,
    )
    rel = f"{POLICIES}/BiliSeedPolicies.swift"
    _check_red(
        failures, "EscapeNoReasonR5", rel, RED_ESCAPE_NO_REASON_R5,
        _at(rel, RED_ESCAPE_NO_REASON_R5, "candidate.singer.contains(seed.singer)"),
        "contains(", expect_count=1,
    )

    # ================= 绿样本：合规写法不误伤 =================
    _check_green(failures, "GreenPlatform", PLATFORM_FILE, GREEN_PLATFORM)
    _check_green(failures, "GreenBiliRulesRow",
                 f"{DISCOVER}/BiliSeedRules.swift", GREEN_BILI_RULES_ROW)
    _check_green(failures, "GreenNonBiliDisplayedTrack",
                 f"{DISCOVER}/DiscoverRules.swift", GREEN_DISCOVER_RULES_NON_BILI)
    _check_green(failures, "GreenBiliSeedResolver",
                 f"{DISCOVER}/BiliSeedResolver.swift", GREEN_BILI_SEED_RESOLVER)
    _check_green(failures, "GreenStreamCore", f"{CORE}/Stream.swift", GREEN_STREAM_CORE)
    _check_green(failures, "GreenPlaybackEngine",
                 f"{PLAYBACK}/PlaybackEngine.swift", GREEN_PLAYBACK_ENGINE)
    _check_green(failures, "GreenDownloadEngine",
                 f"{DOWNLOAD}/DownloadEngine.swift", GREEN_DOWNLOAD_ENGINE)
    _check_green(failures, "GreenSearchRescue",
                 f"{STREAM_DOMAIN}/SearchRescue.swift", GREEN_SEARCH_RESCUE)
    _check_green(failures, "GreenFeaturesScreen",
                 f"{FEATURES_DETAIL}/BiliChartScreen.swift", GREEN_FEATURES_SCREEN)
    _check_green(failures, "GreenPlayerModel",
                 f"{FEATURES_PLAYER}/PlayerModel.swift", GREEN_PLAYER_MODEL)
    _check_green(failures, "GreenHomeBanner",
                 f"{FEATURES_HOME}/BannerView.swift", GREEN_HOME_BANNER)
    _check_green(failures, "GreenAppDemo", f"{APP}/DemoDiscover.swift", GREEN_APP_DEMO)
    _check_green(failures, "GreenPoliciesAndModels",
                 f"{CORE}/Policies/DiscoverPolicies.swift", GREEN_POLICIES_AND_MODELS)
    _check_green(failures, "GreenCommentsAndStrings",
                 f"{DISCOVER}/BiliSeedRules.swift", GREEN_COMMENTS_AND_STRINGS)

    _check_green_tree(failures, "GreenSameLineEscapes", {
        PLATFORM_FILE: GREEN_ESCAPE_PLATFORM,
        f"{DISCOVER}/BiliSeedRules.swift": GREEN_ESCAPE_R2A,
        f"{FEATURES_PLAYER}/PlayerModel.swift": GREEN_ESCAPE_R3A,
        f"{PLAYBACK}/PlaybackEngine.swift": GREEN_ESCAPE_R3E,
        f"{FEATURES_DETAIL}/BiliChartModel.swift": GREEN_ESCAPE_R4,
        f"{POLICIES}/BiliSeedPolicies.swift": GREEN_ESCAPE_R5,
    })

    # ================= 空仓库 / 目录不存在：与既有闸一致 =================
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root))
        if code != 0:
            failures.append(f"空仓库应绿：exit={code}\n{out[:600]}")
        elif "扫描 0 个 Swift 文件" not in out:
            failures.append(f"空仓库输出异常：\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "README.md", "# 没有 ios-v3 的仓\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"没有 ios-v3 的目标目录应绿：exit={code}\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root) / "missing")
        if code != 2:
            failures.append(f"仓库根不存在应 exit 2：exit={code}\n{out[:600]}")

    if failures:
        print("❌ G23 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G23 考试全过（R1 MusicPlatform 封闭（case bilibili/bili/新 case/缺 case/扩展/全仓引用）；"
          "R2 展示身份（B 站行 .kuwo/.netease/resolved/row 平台；展示字段取 resolved；id 取 candidate/kuwo；"
          "displayIdentity/withDisplay 回写；provider/Playback/Player 造 DisplayedTrack；Feature 自造 B 站行）；"
          "R3 取流种子（Feature/Network 构造 TrackSeed/PlaybackTarget/BiliSeedResolver；"
          "Playback/Download 直接造 TrackSeed；缺 TrackSeedProviding；PlaybackTarget 缺 seed/seed: nil）；"
          "R4 Feature 发现层 resolvedRows/seedCache/visibleSongs；"
          "R5 Bili seed 文件 lowercased/folding/元数据 contains/levenshtein/组合写法 红；"
          "合规 B 站行（.local+榜单字段）/BiliSeedResolver/Stream/PlaybackEngine/DownloadEngine/SearchRescue/"
          "Feature 只读/Home/PlayerModel/App Demo/Policy 与注释字符串 绿；"
          "同行逃逸（R1/R2a/R3a/R3e/R4/R5）绿；裸标记/上一行/字符串/块注释/其它闸标记 仍红；"
          "空仓库/缺目录/根不存在 与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
