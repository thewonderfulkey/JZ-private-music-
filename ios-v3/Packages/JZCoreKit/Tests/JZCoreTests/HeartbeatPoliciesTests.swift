import XCTest
import Foundation
@testable import JZCore

/// 心动模式模式位 / 常量 / 默认值 / 时序（S2-1 / S2-2；T2/T5/T8/T10）。
final class HeartbeatPoliciesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeTrack(_ raw: String, title: String, artists: [String]) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: raw),
            title: title, artists: artists, album: "",
            duration: 200, coverURL: nil, platform: .kuwo
        )
    }

    // MARK: - 1. 第 4 模式：固定顺序 / 图标 / 持久化值（T8）

    func testModeOrderIconAndPersistenceValues() {
        // 四模式固定循环顺序：单曲 → 列表 → 随机 → 心动 → 单曲
        XCTAssertEqual(PlaybackMode.allCases, [.repeatOne, .repeatAll, .shuffle, .heartbeat])
        XCTAssertEqual(PlaybackMode.repeatOne.cycled, .repeatAll)
        XCTAssertEqual(PlaybackMode.repeatAll.cycled, .shuffle)
        XCTAssertEqual(PlaybackMode.shuffle.cycled, .heartbeat)
        XCTAssertEqual(PlaybackMode.heartbeat.cycled, .repeatOne)

        // 持久化 raw 值保持 "heartbeat"（旧版 play_mode 兼容）
        XCTAssertEqual(PlaybackMode.repeatOne.rawValue, "repeatOne")
        XCTAssertEqual(PlaybackMode.repeatAll.rawValue, "repeatAll")
        XCTAssertEqual(PlaybackMode.shuffle.rawValue, "shuffle")
        XCTAssertEqual(PlaybackMode.heartbeat.rawValue, "heartbeat")
        XCTAssertEqual(PlaybackMode(rawValue: "heartbeat"), .heartbeat)

        // 模式名
        XCTAssertEqual(PlaybackMode.repeatOne.displayName, "单曲循环")
        XCTAssertEqual(PlaybackMode.repeatAll.displayName, "列表循环")
        XCTAssertEqual(PlaybackMode.shuffle.displayName, "随机播放")
        XCTAssertEqual(PlaybackMode.heartbeat.displayName, "心动模式")

        // 图标（T8）：心动 = sparkles（避免与收藏心形混淆）；其余三模式不变
        XCTAssertEqual(PlaybackMode.heartbeat.symbolName, "sparkles")
        XCTAssertEqual(PlaybackMode.repeatOne.symbolName, "repeat.1")
        XCTAssertEqual(PlaybackMode.repeatAll.symbolName, "repeat")
        XCTAssertEqual(PlaybackMode.shuffle.symbolName, "shuffle")

        // 设置持久化：playModes 含 heartbeat，默认 listLoop；旧键兼容
        XCTAssertEqual(SettingsPolicies.playModes, ["singleLoop", "listLoop", "shuffle", "heartbeat"])
        XCTAssertTrue(SettingsPolicies.playModes.contains("heartbeat"))
        XCTAssertEqual(SettingsPolicies.defaultPlayMode, "listLoop")
        XCTAssertEqual(SettingsPolicies.defaultValue(for: .playMode), .string("listLoop"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("heartbeat"), for: .playMode), .string("heartbeat"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("bogus"), for: .playMode), .string("listLoop"))
        XCTAssertEqual(SettingsPolicies.legacyKey(for: .playMode), "play_mode")
        XCTAssertEqual(SettingsPolicies.legacyKey(for: .heartbeatOldShare), "heartbeat_old_share")

        // 队列来源与起播意图
        XCTAssertEqual(QueueOrigin.heartbeat.rawValue, "heartbeat")
        XCTAssertEqual(QueueOrigin.heartbeat.rawValue, PlaybackMode.heartbeat.rawValue)
        XCTAssertEqual(UserIntentKind.heartbeat.rawValue, "heartbeat")
        XCTAssertFalse(UserIntentKind.heartbeat.isUserInitiated)
        XCTAssertTrue(UserIntentKind.userTap.isUserInitiated)
        XCTAssertTrue(UserIntentKind.restore.isUserInitiated)
        XCTAssertFalse(UserIntentKind.autoNext.isUserInitiated)

        // 状态文件（T7 单文件唯一写者）与事件上限
        XCTAssertEqual(HeartbeatPolicies.stateFilePath, "Data/HeartbeatState.json")
        XCTAssertEqual(HeartbeatPolicies.maxPlayEvents, 600)
    }

    // MARK: - 2. 参数唯一表（D-05 实现口径 + 2026-12-17 补入特征系数）

    func testPolicyConstants() {
        // 五通道：权重 / knee / 半衰期
        XCTAssertEqual(HeartbeatPolicies.wDownload, 1.00, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wFavorite, 0.80, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wImport, 0.70, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wSearch, 0.60, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wPlay, 0.40, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.kneeDownload, 5.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.kneeFavorite, 8.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.kneeImport, 120.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.kneeSearch, 10.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.kneePlay, 30.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.halfLifeDownloadDays, 60.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.halfLifeFavoriteDays, 45.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.halfLifeImportDays, 30.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.halfLifeSearchDays, 10.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.halfLifePlayDays, 14.0, accuracy: 1e-12)

        // 打分七项 + 已知档位 + prior/fresh/searchHit
        XCTAssertEqual(HeartbeatPolicies.weightContent, 0.34, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightSeed, 0.06, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightArtist, 0.26, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightKnown, 0.12, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightPrior, 0.08, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightFresh, 0.08, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightSearchHit, 0.06, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownDownload, 100.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownFavorite, 85.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownPlaylist, 72.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.priorBase, 60.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.priorStep, 6.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.freshUnplayed, 100.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchHitMultiplier, 2.5, accuracy: 1e-12)

        // 特征 / 通道内系数（旧版实现口径，2026-12-17 补入唯一表）
        XCTAssertEqual(HeartbeatPolicies.featureSingerWeight, 2.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.featureLanguageWeight, 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.featureTagWeight, 1.5, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.featureBigramWeight, 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.tagShareFactor, 0.8, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchArtistShareFactor, 0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchConvertedQuality, 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchUnconvertedQuality, 0.5, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.seen7dDays, 7.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.kneeFloor, 0.5, accuracy: 1e-12)

        // 理由阈值
        XCTAssertEqual(HeartbeatPolicies.reasonSearchHintThreshold, 0.12, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.reasonArtistAffinityThreshold, 35.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.reasonSeedSimilarityThreshold, 70.0, accuracy: 1e-12)

        // 去重 / 惩罚（T4）
        XCTAssertEqual(HeartbeatPolicies.dislikedArtistFactor, 0.15, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.sameArtistLastFactor, 0.30, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.seen7dFactor, 0.15, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.tagBreakFactor, 0.55, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.sameArtistWindowLimit, 3)
        XCTAssertEqual(HeartbeatPolicies.sameArtistRecentWindow, 2)
        XCTAssertEqual(HeartbeatPolicies.artistWindowSize, 20)
        XCTAssertEqual(HeartbeatPolicies.tagWindowSize, 5)
        XCTAssertEqual(HeartbeatPolicies.sessionPlayedLimit, 200)

        // MMR 多样性
        XCTAssertEqual(HeartbeatPolicies.mmrPenaltyPerSim, 22.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.mmrRecentWindow, 5)
        XCTAssertEqual(HeartbeatPolicies.shortlistPrefix, 14)
        XCTAssertEqual(HeartbeatPolicies.shortlistLimit, 3)

        // 播放质量 / 候选可播
        XCTAssertEqual(HeartbeatPolicies.playQualityFloor, 0.3, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.playQualityMax, 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.playQualityShortTrackSeconds, 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.playQualityShortCompleted, 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.playQualityShortIncomplete, 0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.candidateMinSeconds, 45.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.candidateMaxSeconds, 1200.0, accuracy: 1e-12)

        // 召回 / 候选池
        XCTAssertEqual(HeartbeatPolicies.topArtistLimit, 4)
        XCTAssertEqual(HeartbeatPolicies.topTagLimit, 3)
        XCTAssertEqual(HeartbeatPolicies.recallQueryLimit, 3)
        XCTAssertEqual(HeartbeatPolicies.recallSearchLimit, 20)
        XCTAssertEqual(HeartbeatPolicies.recallPoolLimit, 40)
        XCTAssertEqual(HeartbeatPolicies.keywordMinLength, 2)
        XCTAssertEqual(HeartbeatPolicies.keywordMaxLength, 12)
        XCTAssertEqual(HeartbeatPolicies.candidatePerArtistLimit, 2)

        // 旧爱池 / 热榜（T3/T9）
        XCTAssertEqual(HeartbeatPolicies.oldChannelFreshnessHours, 48.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.stalenessMaxBonus, 18.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.stalenessPerDay, 0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.hotSourceSize, 60)
        XCTAssertEqual(HeartbeatPolicies.hotPoolLimit, 20)
        XCTAssertEqual(HeartbeatPolicies.hotFreshnessDays, 7.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.hotBaseScore, 100.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.coldStartPlayThreshold, 3)

        // 事件 / 落盘（T7）
        XCTAssertEqual(HeartbeatPolicies.maxPlayEvents, 600)
        XCTAssertEqual(HeartbeatPolicies.playCompleteToleranceSeconds, 0.5, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.playCompletePositionRatio, 0.98, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.stateFilePath, "Data/HeartbeatState.json")

        // 时间换算与回填
        XCTAssertEqual(HeartbeatPolicies.secondsPerDay, 86_400.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.secondsPerHour, 3_600.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchBackfillStepDays, 1.5, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchBackfillMaxDays, 30.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.favoriteBackfillDays, 30.0, accuracy: 1e-12)

        // 熟悉度滑杆（M5 已交付口径，T5 不改）
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareDefault, 1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareRange, 0.0...0.6)
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareStep, 0.05, accuracy: 1e-12)
        XCTAssertEqual(SettingsPolicies.defaultValue(for: .heartbeatOldShare).doubleValue!,
                       1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(SettingsPolicies.clamp(.double(0.5), for: .heartbeatOldShare), .double(0.5))
        XCTAssertEqual(SettingsPolicies.clamp(.double(0.61), for: .heartbeatOldShare), .double(0.6))
        XCTAssertEqual(SettingsPolicies.clamp(.double(-1.0), for: .heartbeatOldShare), .double(0.0))
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 1.0 / 3.0), "约 3 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.0), "全是新歌")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.6), "约 2 首里 1 首旧")
        XCTAssertTrue(SettingKey.allCases.contains(.heartbeatOldShare))
    }

    // MARK: - 3. 时序（T2：标准 vs Demo 缩短）

    func testTimingStandardAndDemo() {
        let standard = HeartbeatTiming.standard
        XCTAssertEqual(standard.planDelay, .seconds(2))
        XCTAssertEqual(standard.fallbackWait, .seconds(10))
        XCTAssertEqual(standard.livePlanBudget, .seconds(8))
        XCTAssertEqual(standard.lookaheadBudget, .seconds(25))
        XCTAssertEqual(standard.candidateResolve, .seconds(8))
        XCTAssertEqual(standard.planAttempts, 4)
        XCTAssertEqual(standard.lookahead, 2)

        let demo = HeartbeatTiming.demo
        XCTAssertEqual(demo.planDelay, .milliseconds(60))
        XCTAssertEqual(demo.fallbackWait, .seconds(1))
        XCTAssertEqual(demo.livePlanBudget, .seconds(2))
        XCTAssertEqual(demo.lookaheadBudget, .seconds(5))
        XCTAssertEqual(demo.candidateResolve, .seconds(2))
        XCTAssertEqual(demo.planAttempts, 4)
        XCTAssertEqual(demo.lookahead, 2)

        // Demo 只缩短等待，不改变 lookahead/attempts 语义
        XCTAssertLessThan(demo.planDelay, standard.planDelay)
        XCTAssertLessThan(demo.fallbackWait, standard.fallbackWait)
        XCTAssertLessThan(demo.livePlanBudget, standard.livePlanBudget)
        XCTAssertLessThan(demo.lookaheadBudget, standard.lookaheadBudget)
        XCTAssertLessThan(demo.candidateResolve, standard.candidateResolve)
        XCTAssertEqual(demo.lookahead, standard.lookahead)
        XCTAssertEqual(demo.planAttempts, standard.planAttempts)
        XCTAssertEqual(HeartbeatTiming.standard, standard)
        XCTAssertNotEqual(HeartbeatTiming.standard, demo)
    }

    // MARK: - 4. 冻结契约值类型默认值

    func testContractDefaults() {
        // 画像
        XCTAssertTrue(HeartbeatProfile().isEmpty)
        XCTAssertTrue(HeartbeatProfile().vec.isEmpty)
        XCTAssertTrue(HeartbeatProfile().artist.isEmpty)
        XCTAssertTrue(HeartbeatProfile().tag.isEmpty)
        XCTAssertTrue(HeartbeatProfile().lastPlayed.isEmpty)
        XCTAssertTrue(HeartbeatProfile().playCount.isEmpty)
        XCTAssertTrue(HeartbeatProfile().seen7d.isEmpty)
        XCTAssertTrue(HeartbeatProfile().searchHints.isEmpty)
        XCTAssertTrue(HeartbeatProfile().topArtists.isEmpty)
        XCTAssertTrue(HeartbeatProfile().topTags.isEmpty)
        XCTAssertFalse(HeartbeatProfile(vec: ["a": 1.0]).isEmpty)
        XCTAssertFalse(HeartbeatProfile(artist: ["a": 1.0]).isEmpty)

        // 快照
        XCTAssertEqual(HeartbeatSnapshot.idle, HeartbeatSnapshot())
        XCTAssertFalse(HeartbeatSnapshot.idle.isActive)
        XCTAssertNil(HeartbeatSnapshot.idle.currentPick)
        XCTAssertNil(HeartbeatSnapshot.idle.currentReasonText)
        XCTAssertTrue(HeartbeatSnapshot.idle.upcoming.isEmpty)
        XCTAssertNil(HeartbeatSnapshot.idle.notice)
        XCTAssertFalse(HeartbeatSnapshot.idle.isPlanning)
        XCTAssertEqual(HeartbeatSnapshot.idle.dislikedCount, 0)

        // 信号
        let t1 = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let t2 = makeTrack("t2", title: "十年", artists: ["陈奕迅"])
        let emptySignals = HeartbeatSignals(now: now)
        XCTAssertTrue(emptySignals.downloads.isEmpty)
        XCTAssertTrue(emptySignals.favorites.isEmpty)
        XCTAssertTrue(emptySignals.imports.isEmpty)
        XCTAssertTrue(emptySignals.searches.isEmpty)
        XCTAssertTrue(emptySignals.plays.isEmpty)
        XCTAssertEqual(emptySignals.now, now)
        XCTAssertTrue(emptySignals.downloadedIDs.isEmpty)
        XCTAssertTrue(emptySignals.favoriteIDs.isEmpty)
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: t1, at: now), DatedTrack(track: t1, at: now.addingTimeInterval(-10))],
            favorites: [DatedTrack(track: t2, at: now)],
            imports: [HeartbeatImportSignal(track: t1, playlistName: "歌单", at: now)],
            searches: [DatedKeyword(keyword: "晴天", at: now)],
            plays: [HeartbeatPlayEvent(track: t1, startedAt: now)],
            now: now
        )
        XCTAssertEqual(signals.downloadedIDs, [t1.id])
        XCTAssertEqual(signals.favoriteIDs, [t2.id])
        XCTAssertEqual(signals.downloads.count, 2)
        XCTAssertEqual(signals.imports.first?.playlistName, "歌单")
        XCTAssertEqual(signals.searches.first?.keyword, "晴天")
        XCTAssertEqual(signals.plays.count, 1)

        // 播放事件默认值：listenedSeconds 0 / completed false
        let event = HeartbeatPlayEvent(track: t1, startedAt: now)
        XCTAssertEqual(event.listenedSeconds, 0)
        XCTAssertFalse(event.completed)
        XCTAssertEqual(event.track, t1)
        XCTAssertEqual(event.startedAt, now)
        let explicit = HeartbeatPlayEvent(track: t1, startedAt: now, listenedSeconds: 120, completed: true)
        XCTAssertEqual(explicit.listenedSeconds, 120)
        XCTAssertTrue(explicit.completed)

        // 排序上下文默认空
        let context = HeartbeatRankContext()
        XCTAssertTrue(context.sessionPlayed.isEmpty)
        XCTAssertTrue(context.queuedIDs.isEmpty)
        XCTAssertTrue(context.recentTracks.isEmpty)
        XCTAssertTrue(context.recentArtists.isEmpty)
        XCTAssertTrue(context.recentTags.isEmpty)
        XCTAssertTrue(context.dislikedSongs.isEmpty)
        XCTAssertTrue(context.dislikedArtists.isEmpty)
        XCTAssertTrue(context.seen7d.isEmpty)

        // 通道枚举（5）与 isOld
        XCTAssertEqual(HeartbeatChannel.allCases, [.recall, .oldLove, .playlist, .hot, .library])
        XCTAssertFalse(HeartbeatChannel.recall.isOld)
        XCTAssertTrue(HeartbeatChannel.oldLove.isOld)
        XCTAssertTrue(HeartbeatChannel.playlist.isOld)
        XCTAssertFalse(HeartbeatChannel.hot.isOld)
        XCTAssertTrue(HeartbeatChannel.library.isOld)
        XCTAssertEqual(HeartbeatChannel.oldLove.rawValue, "oldLove")
        XCTAssertEqual(HeartbeatChannel.hot.rawValue, "hot")

        // 下首原因（T11 三入口 + 点播）
        XCTAssertEqual(HeartbeatNextReason.trackEnded.rawValue, "trackEnded")
        XCTAssertEqual(HeartbeatNextReason.userNext.rawValue, "userNext")
        XCTAssertEqual(HeartbeatNextReason.dislike.rawValue, "dislike")
        XCTAssertEqual(HeartbeatNextReason.upcomingPlay.rawValue, "upcomingPlay")

        // 值类型构造
        let hint = HeartbeatSearchHint(keyword: "晴天", weight: 0.3)
        XCTAssertEqual(hint.keyword, "晴天")
        XCTAssertEqual(hint.weight, 0.3, accuracy: 1e-12)
        let scored = HeartbeatScored(track: t1, score: 61.5, reason: .favorite, detail: "周杰伦")
        XCTAssertEqual(scored.track, t1)
        XCTAssertEqual(scored.score, 61.5, accuracy: 1e-12)
        XCTAssertEqual(scored.reason, .favorite)
        XCTAssertEqual(scored.detail, "周杰伦")
        let entry = HeartbeatHotEntry(track: t1, rank: 4)
        XCTAssertEqual(entry.track, t1)
        XCTAssertEqual(entry.rank, 4)
        let pick = HeartbeatPick(track: t1, reason: .explore, detail: "", score: 10, channel: .recall)
        XCTAssertNil(pick.chartRank)
        XCTAssertEqual(pick.track, t1)
        XCTAssertEqual(pick.channel, .recall)
        let recommendation: HeartbeatRecommendation = pick
        XCTAssertEqual(recommendation, pick)
    }
}
