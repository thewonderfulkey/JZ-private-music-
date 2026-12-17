#if DEBUG
import Foundation
import JZCore
import JZDomain

// M7-S2 心动模式离线演示夹具（仅 DEBUG；只在 `JZ_DEMO=1` 时由 `AppContainer+Heartbeat` 注入）。
//
// 口径（计划 §8.3 / lead 2026-12-17 定稿）：
// - 只替换「外部端口」：信号（`DemoHeartbeatSignals`）、候选搜索（`DemoHeartbeatSearch`）、
//   规划失败时的热榜口（`DemoHeartbeatHotFailure`）；**推荐/队列/播放仍走真实 `HeartbeatEngine`
//   + `PlaybackEngine` + `PlayerModel`**，不另写引擎/规则/文案；
// - 候选池与信号共用 TrackID（这样下载/收藏/导入理由在首条即可出现，UI 用例可硬断言）；
// - 不读真实库/网络/文件；时间用相对 `now` 的固定 age（`HeartbeatPolicies.secondsPerDay`）。
//
// 场景变量（仅 DEBUG + `JZ_DEMO=1`；大小写不敏感）：
// | 变量 | 值 | 行为 |
// |---|---|---|
// | `JZ_HEARTBEAT_SIGNALS` | `seeded`（默认） | 五路信号 fixture（见下）；候选 001..030 |
// | | `cold` | 信号全空 + 候选仍可搜；首 pick 走真实 demo 热榜（`Demo 热歌 001` → `热歌榜第 1 名`） |
// | `JZ_HEARTBEAT_PLAN` | `ok`（默认） | 正常规划 |
// | | `fail` | 信号空 + 候选空 + 热榜 `.failure(.offline)` → 降级提示/回列表顺序（不无限转圈） |
// | | `slow` | seeded 信号 + `HeartbeatTiming.standard`（忽略 FAST；用于观察规划中态） |
// | `JZ_HEARTBEAT_FAST` | `1` | 用 `HeartbeatTiming.demo`（缩短规划/降级等待） |
//
// seeded fixture（与 `HeartbeatUITests` 断言一致）：
// - 候选 `Demo 心动 001..030`：id `demo-hb-N`、title `Demo 心动 00N`、artist `Demo 歌手 ((N-1)%6+1)`、
//   duration 200、platform kuwo；
// - 下载：`Demo 心动 001`（歌手 1，now-1d）；
// - 收藏：`Demo 心动 002`（歌手 2，now-0.5d）、`003`（歌手 3，now-10d）、`004`（歌手 4，now-20d）；
// - 导入：「Demo 歌单」含 `Demo 心动 005`（歌手 5）、`006`（歌手 6），importedAt now-5d；
// - 搜索 2 词：「心动」（now-1d）、「歌手」（now-2d）；
// - 播放事件 4 条：`Demo 播放 001..004`（歌手 2..5，startedAt now-1d..now-4d，listened 200，completed）。
// 预期首 pick `Demo 心动 001`（「你下载过 Demo 歌手 1 的歌」）→ 次 pick `Demo 心动 002`（「你收藏过 Demo 歌手 2」）。

// MARK: - 场景 / 时序

enum DemoHeartbeatScenario: String, Sendable {
    case seeded
    case cold
    case planFail

    static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment)
        -> DemoHeartbeatScenario {
        let plan = (environment["JZ_HEARTBEAT_PLAN"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if plan == "fail" { return .planFail }
        let signals = (environment["JZ_HEARTBEAT_SIGNALS"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if signals == "cold" { return .cold }
        return .seeded
    }

    /// 仅 App 选择 timing，不写数字；`slow` 固定用标准时序（忽略 FAST），其余按 `JZ_HEARTBEAT_FAST`。
    static func timing(environment: [String: String] = ProcessInfo.processInfo.environment)
        -> HeartbeatTiming {
        let plan = (environment["JZ_HEARTBEAT_PLAN"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if plan == "slow" { return .standard }
        return environment["JZ_HEARTBEAT_FAST"] == "1" ? .demo : .standard
    }
}

// MARK: - 夹具

enum DemoHeartbeatFixtures {
    static let trackLength: Double = 200 // gate-g01-ok 演示数据（候选/事件曲长）
    static let candidateCount = 30
    static let artistCycle = 6
    static let playedEventCount = 4
    static let importedAtAgeDays = 5.0 // gate-g01-ok 演示数据（导入时间相对 now 的 age）
    static let downloadAgeDays = 1.0 // gate-g01-ok
    static let favoriteRecentAgeDays = 0.5 // gate-g01-ok
    static let favoriteMidAgeDays = 10.0 // gate-g01-ok
    static let favoriteOldAgeDays = 20.0 // gate-g01-ok
    static let searchFirstAgeDays = 1.0 // gate-g01-ok
    static let searchSecondAgeDays = 2.0 // gate-g01-ok

    /// 候选：`Demo 心动 001..030`，歌手按 `(N-1)%6+1` 轮转（001→歌手1 … 006→歌手6、007→歌手1）。
    static func candidate(number: Int) -> DisplayedTrack {
        let artistNumber = (number - 1) % artistCycle + 1
        let padded = String(format: "%03d", number)
        return makeTrack(id: "demo-hb-\(number)",
                         title: "Demo 心动 \(padded)",
                         artist: "Demo 歌手 \(artistNumber)")
    }

    static let candidates: [DisplayedTrack] = (1...candidateCount).map { candidate(number: $0) }

    /// 播放事件曲：`Demo 播放 001..004`（歌手 2..5）；只进画像，不作为候选。
    static func playedTrack(number: Int) -> DisplayedTrack {
        let padded = String(format: "%03d", number)
        return makeTrack(id: "demo-hb-play-\(number)",
                         title: "Demo 播放 \(padded)",
                         artist: "Demo 歌手 \(number + 1)")
    }

    static let playedTracks: [DisplayedTrack] = (1...playedEventCount).map { playedTrack(number: $0) }

    static func makeTrack(id: String, title: String, artist: String) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: id),
                       title: title,
                       artists: [artist],
                       album: "Demo 心动专辑",
                       duration: trackLength,
                       coverURL: nil,
                       platform: .kuwo)
    }

    static func day(_ count: Double) -> TimeInterval {
        count * HeartbeatPolicies.secondsPerDay
    }

    /// seeded 五路信号（相对 `now` 的固定 age；首条命中下载、次条命中收藏）。
    static func seededSignals(now: Date) -> HeartbeatSignals {
        let pool = candidates
        let downloads = [DatedTrack(track: pool[0], at: now.addingTimeInterval(-day(downloadAgeDays)))]
        let favorites = [
            DatedTrack(track: pool[1], at: now.addingTimeInterval(-day(favoriteRecentAgeDays))),
            DatedTrack(track: pool[2], at: now.addingTimeInterval(-day(favoriteMidAgeDays))),
            DatedTrack(track: pool[3], at: now.addingTimeInterval(-day(favoriteOldAgeDays))),
        ]
        let importAt = now.addingTimeInterval(-day(importedAtAgeDays))
        let imports = [
            HeartbeatImportSignal(track: pool[4], playlistName: "Demo 歌单", at: importAt),
            HeartbeatImportSignal(track: pool[5], playlistName: "Demo 歌单", at: importAt),
        ]
        let searches = [
            DatedKeyword(keyword: "心动", at: now.addingTimeInterval(-day(searchFirstAgeDays))),
            DatedKeyword(keyword: "歌手", at: now.addingTimeInterval(-day(searchSecondAgeDays))),
        ]
        let plays = playedTracks.enumerated().map { index, track in
            HeartbeatPlayEvent(track: track,
                               startedAt: now.addingTimeInterval(-day(Double(index + 1))),
                               listenedSeconds: trackLength,
                               completed: true)
        }
        return HeartbeatSignals(downloads: downloads, favorites: favorites, imports: imports,
                                searches: searches, plays: plays, now: now)
    }
}

// MARK: - 外部端口：信号

/// 信号端口替身：seeded 返回固定五路 fixture；cold / planFail 返回空信号（不读真实库，避免跨用例残留）。
struct DemoHeartbeatSignals: HeartbeatSignalReading {
    let scenario: DemoHeartbeatScenario

    init(scenario: DemoHeartbeatScenario) {
        self.scenario = scenario
    }

    func signals(now: Date) async -> HeartbeatSignals {
        switch scenario {
        case .seeded:
            return DemoHeartbeatFixtures.seededSignals(now: now)
        case .cold, .planFail:
            return HeartbeatSignals(now: now)
        }
    }
}

// MARK: - 外部端口：候选搜索

/// 候选搜索替身（`SearchServing`）：不调真实 `SearchEngine`、不写搜索历史；
/// seeded/cold 对任何查询都返回同一固定序 `Demo 心动 001..030`，planFail 返回空。
struct DemoHeartbeatSearch: SearchServing {
    let scenario: DemoHeartbeatScenario

    init(scenario: DemoHeartbeatScenario) {
        self.scenario = scenario
    }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        let songs = scenario == .planFail ? [] : DemoHeartbeatFixtures.candidates
        return SearchOutcome(request: request, songs: songs, platformStatus: [],
                             mergedCount: songs.count, dedupedCount: 0, hasMore: false)
    }

    func suggest(_ prefix: String) async -> [Suggestion] {
        []
    }
}

// MARK: - 外部端口：热榜失败替身

/// `JZ_HEARTBEAT_PLAN=fail` 专用：热榜口直接失败（不动 `DiscoverRepository`、不写发现页缓存）。
/// 其余场景热榜走真实 `discoverRepository.loadChartSongs(force: false)`（demo = `Demo 热歌`）。
struct DemoHeartbeatHotFailure: HeartbeatHotChartReading {
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        .failure(.offline)
    }
}
#endif
