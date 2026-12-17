import XCTest
import Foundation
@testable import JZCore

/// 心动模式打分 / 理由 / 惩罚 / MMR / 候选池 / 热榜（FR-HB-003/004/008；S2-3/S2-4）。
final class HeartbeatRankTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func makeTrack(_ raw: String, title: String, artists: [String],
                           duration: TimeInterval = 200) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: raw),
            title: title, artists: artists, album: "",
            duration: duration, coverURL: nil, platform: .kuwo
        )
    }

    private func context(sessionPlayed: Set<TrackID> = [], queuedIDs: Set<TrackID> = [],
                         recentTracks: [DisplayedTrack] = [], recentArtists: [String] = [],
                         recentTags: Set<String> = [], dislikedSongs: Set<TrackID> = [],
                         dislikedArtists: Set<String> = [],
                         seen7d: Set<TrackID> = []) -> HeartbeatRankContext {
        HeartbeatRankContext(sessionPlayed: sessionPlayed, queuedIDs: queuedIDs,
                             recentTracks: recentTracks, recentArtists: recentArtists,
                             recentTags: recentTags, dislikedSongs: dislikedSongs,
                             dislikedArtists: dislikedArtists, seen7d: seen7d)
    }

    private func assertReason(_ track: DisplayedTrack, profile: HeartbeatProfile,
                              seed: DisplayedTrack?, downloaded: Bool, favorited: Bool,
                              playlistName: String?, chartRank: Int? = nil,
                              _ expectedReason: RecommendationReason, _ expectedDetail: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let result = HeartbeatRanker.reason(for: track, profile: profile, seed: seed,
                                            downloaded: downloaded, favorited: favorited,
                                            playlistName: playlistName, chartRank: chartRank)
        XCTAssertEqual(result.reason, expectedReason, file: file, line: line)
        XCTAssertEqual(result.detail, expectedDetail, file: file, line: line)
        let scored = HeartbeatRanker.score(track: track, profile: profile, seed: seed,
                                           downloaded: downloaded, favorited: favorited,
                                           playlistName: playlistName, priorIndex: 0,
                                           chartRank: chartRank)
        XCTAssertEqual(scored.track, track, file: file, line: line)
        XCTAssertEqual(scored.reason, expectedReason, file: file, line: line)
        XCTAssertEqual(scored.detail, expectedDetail, file: file, line: line)
    }

    private func text(_ track: DisplayedTrack, profile: HeartbeatProfile, seed: DisplayedTrack?,
                      downloaded: Bool, favorited: Bool, playlistName: String?,
                      chartRank: Int? = nil) -> String {
        let result = HeartbeatRanker.reason(for: track, profile: profile, seed: seed,
                                            downloaded: downloaded, favorited: favorited,
                                            playlistName: playlistName, chartRank: chartRank)
        return HeartbeatCopy.reasonText(result.reason, detail: result.detail)
    }

    // MARK: - 1. 七项打分公式

    func testScoreSevenTermsFormula() {
        // 权重唯一表；七项之和 = 1.0
        XCTAssertEqual(HeartbeatPolicies.weightContent, 0.34, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightSeed, 0.06, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightArtist, 0.26, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightKnown, 0.12, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightPrior, 0.08, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightFresh, 0.08, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.weightSearchHit, 0.06, accuracy: 1e-12)
        let weightSum = HeartbeatPolicies.weightContent + HeartbeatPolicies.weightSeed
            + HeartbeatPolicies.weightArtist + HeartbeatPolicies.weightKnown
            + HeartbeatPolicies.weightPrior + HeartbeatPolicies.weightFresh
            + HeartbeatPolicies.weightSearchHit
        XCTAssertEqual(weightSum, 1.0, accuracy: 1e-12)

        XCTAssertEqual(HeartbeatPolicies.knownDownload, 100.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownFavorite, 85.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownPlaylist, 72.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.priorBase, 60.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.priorStep, 6.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.freshUnplayed, 100.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.searchHitMultiplier, 2.5, accuracy: 1e-12)

        let jay = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let features = HeartbeatProfileRules.features(jay)

        // 全证据：content=100, seed=100, artist=50, known=100, prior=60-3*6=42, fresh=100, searchHit=100
        let full = HeartbeatProfile(
            vec: features,
            artist: ["周杰伦": 0.5],
            searchHints: [HeartbeatSearchHint(keyword: "晴天", weight: 0.4)]
        )
        let scored = HeartbeatRanker.score(
            track: jay, profile: full, seed: jay,
            downloaded: true, favorited: true, playlistName: "歌单", priorIndex: 3
        )
        // 0.34*100 + 0.06*100 + 0.26*50 + 0.12*100 + 0.08*42 + 0.08*100 + 0.06*100
        let expected = 34.0 + 6.0 + 13.0 + 12.0 + 3.36 + 8.0 + 6.0
        XCTAssertEqual(scored.score, expected, accuracy: 1e-9)
        XCTAssertEqual(scored.track, jay)
        XCTAssertEqual(scored.reason, .download)
        XCTAssertEqual(scored.detail, "周杰伦")

        // 逐项隔离（用 lastPlayed 把 fresh 归零，priorIndex=10 把 prior 归零）
        let stale = HeartbeatProfile(lastPlayed: [jay.id: now])
        let baseArgs: (HeartbeatProfile, DisplayedTrack?, Bool, Bool, String?, Int) =
            (stale, nil, false, false, nil, 10)

        // ① content
        let contentOnly = HeartbeatRanker.score(track: jay,
                                                profile: HeartbeatProfile(vec: features, lastPlayed: [jay.id: now]),
                                                seed: baseArgs.1, downloaded: baseArgs.2,
                                                favorited: baseArgs.3, playlistName: baseArgs.4,
                                                priorIndex: baseArgs.5)
        XCTAssertEqual(contentOnly.score, 0.34 * 100, accuracy: 1e-9)

        // ② seed
        let seedOnly = HeartbeatRanker.score(track: jay, profile: stale, seed: jay,
                                             downloaded: false, favorited: false, playlistName: nil,
                                             priorIndex: 10)
        XCTAssertEqual(seedOnly.score, 0.06 * 100, accuracy: 1e-9)

        // ③ artist（min(1, ...) 封顶）
        let artistHalf = HeartbeatRanker.score(track: jay, profile: HeartbeatProfile(artist: ["周杰伦": 0.5], lastPlayed: [jay.id: now]),
                                               seed: nil, downloaded: false, favorited: false,
                                               playlistName: nil, priorIndex: 10)
        XCTAssertEqual(artistHalf.score, 0.26 * 50, accuracy: 1e-9)
        let artistFull = HeartbeatRanker.score(track: jay, profile: HeartbeatProfile(artist: ["周杰伦": 1.0], lastPlayed: [jay.id: now]),
                                               seed: nil, downloaded: false, favorited: false,
                                               playlistName: nil, priorIndex: 10)
        XCTAssertEqual(artistFull.score, 0.26 * 100, accuracy: 1e-9)
        let artistClamped = HeartbeatRanker.score(track: jay, profile: HeartbeatProfile(artist: ["周杰伦": 1.5], lastPlayed: [jay.id: now]),
                                                  seed: nil, downloaded: false, favorited: false,
                                                  playlistName: nil, priorIndex: 10)
        XCTAssertEqual(artistClamped.score, 0.26 * 100, accuracy: 1e-9)
        let artistLow = HeartbeatRanker.score(track: jay, profile: HeartbeatProfile(artist: ["周杰伦": 0.35], lastPlayed: [jay.id: now]),
                                              seed: nil, downloaded: false, favorited: false,
                                              playlistName: nil, priorIndex: 10)
        XCTAssertEqual(artistLow.score, 0.26 * 35, accuracy: 1e-9)

        // ④ known：下载 100 / 收藏 85 / 导入歌单 72；空歌单名等同无歌单
        let knownDownload = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                                  downloaded: true, favorited: true, playlistName: "歌单",
                                                  priorIndex: 10)
        XCTAssertEqual(knownDownload.score, 0.12 * 100, accuracy: 1e-9)
        let knownFavorite = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                                  downloaded: false, favorited: true, playlistName: "歌单",
                                                  priorIndex: 10)
        XCTAssertEqual(knownFavorite.score, 0.12 * 85, accuracy: 1e-9)
        let knownPlaylist = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                                  downloaded: false, favorited: false, playlistName: "歌单",
                                                  priorIndex: 10)
        XCTAssertEqual(knownPlaylist.score, 0.12 * 72, accuracy: 1e-9)
        let emptyPlaylist = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                                  downloaded: false, favorited: false, playlistName: "",
                                                  priorIndex: 10)
        XCTAssertEqual(emptyPlaylist.score, 0.0, accuracy: 1e-9)

        // ⑤ prior：max(0, 60 - max(0, priorIndex) * 6)
        let expectedPrior: [(Int, Double)] = [
            (-3, 60.0), (0, 60.0), (1, 54.0), (2, 48.0), (3, 42.0),
            (5, 30.0), (9, 6.0), (10, 0.0), (11, 0.0), (100, 0.0),
        ]
        for (priorIndex, prior) in expectedPrior {
            let result = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                               downloaded: false, favorited: false,
                                               playlistName: nil, priorIndex: priorIndex)
            XCTAssertEqual(result.score, 0.08 * prior, accuracy: 1e-9, "priorIndex=\(priorIndex)")
        }

        // ⑥ fresh：从未播放 100 → +8；播放过 0
        let fresh = HeartbeatRanker.score(track: jay, profile: HeartbeatProfile(), seed: nil,
                                          downloaded: false, favorited: false, playlistName: nil,
                                          priorIndex: 10)
        XCTAssertEqual(fresh.score, 0.08 * 100, accuracy: 1e-9)
        let notFresh = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                             downloaded: false, favorited: false, playlistName: nil,
                                             priorIndex: 10)
        XCTAssertEqual(notFresh.score, 0.0, accuracy: 1e-9)

        // ⑦ searchHit：min(1, hint.weight * 2.5) * 100
        let hitCases: [(Double, Double)] = [
            (0.12, 0.12 * 2.5), (0.2, 0.2 * 2.5), (0.3, 0.3 * 2.5), (0.4, 1.0),
            (0.5, 1.0), (1.0, 1.0), (0.0, 0.0),
        ]
        for (weight, factor) in hitCases {
            let profile = HeartbeatProfile(lastPlayed: [jay.id: now],
                                           searchHints: [HeartbeatSearchHint(keyword: "晴天", weight: weight)])
            let result = HeartbeatRanker.score(track: jay, profile: profile, seed: nil,
                                               downloaded: false, favorited: false,
                                               playlistName: nil, priorIndex: 10)
            XCTAssertEqual(result.score, 0.06 * factor * 100, accuracy: 1e-9, "weight=\(weight)")
        }
        // 不匹配的 hint 不贡献搜索命中分
        let nonMatching = HeartbeatRanker.score(
            track: jay,
            profile: HeartbeatProfile(lastPlayed: [jay.id: now],
                                      searchHints: [HeartbeatSearchHint(keyword: "陈奕迅", weight: 0.9)]),
            seed: nil, downloaded: false, favorited: false, playlistName: nil, priorIndex: 10
        )
        XCTAssertEqual(nonMatching.score, 0.0, accuracy: 1e-9)
    }

    // MARK: - 2. 理由优先级（最强证据）

    func testReasonPriorityFollowsStrongestEvidence() {
        let jay = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let fullProfile = HeartbeatProfile(
            artist: ["周杰伦": 1.0],
            searchHints: [HeartbeatSearchHint(keyword: "晴天", weight: 0.5)]
        )
        let emptyProfile = HeartbeatProfile()

        // 下载 > 收藏 > 导入 > 搜索 > 常听歌手 > 种子 > 探索
        assertReason(jay, profile: fullProfile, seed: jay, downloaded: true, favorited: true,
                     playlistName: "我的歌单", .download, "周杰伦")
        assertReason(jay, profile: fullProfile, seed: jay, downloaded: false, favorited: true,
                     playlistName: "我的歌单", .favorite, "周杰伦")
        assertReason(jay, profile: fullProfile, seed: jay, downloaded: false, favorited: false,
                     playlistName: "我的歌单", .playlist, "我的歌单")
        assertReason(jay, profile: fullProfile, seed: jay, downloaded: false, favorited: false,
                     playlistName: nil, .search, "晴天")
        assertReason(jay, profile: HeartbeatProfile(artist: ["周杰伦": 1.0]), seed: jay,
                     downloaded: false, favorited: false, playlistName: nil, .artist, "周杰伦")
        assertReason(jay, profile: emptyProfile, seed: jay, downloaded: false, favorited: false,
                     playlistName: nil, .seed, "晴天")
        assertReason(jay, profile: emptyProfile, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .explore, "")

        // 热榜池（chartRank 传入）恒为 hot，官方原序名次作 detail；覆盖已知证据
        assertReason(jay, profile: fullProfile, seed: jay, downloaded: true, favorited: true,
                     playlistName: "我的歌单", chartRank: 7, .hot, "7")
        assertReason(jay, profile: fullProfile, seed: jay, downloaded: false, favorited: false,
                     playlistName: nil, chartRank: 3, .hot, "3")
        assertReason(jay, profile: emptyProfile, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, chartRank: 1, .hot, "1")

        // 下载但未收藏不会出现「收藏」证据：只给 downloaded
        assertReason(jay, profile: emptyProfile, seed: nil, downloaded: true, favorited: false,
                     playlistName: nil, .download, "周杰伦")
        // 收藏 + 歌单：收藏优先
        assertReason(jay, profile: emptyProfile, seed: nil, downloaded: false, favorited: true,
                     playlistName: "我的歌单", .favorite, "周杰伦")
    }

    // MARK: - 3. 理由阈值边界

    func testReasonThresholds() {
        let jay = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        XCTAssertEqual(HeartbeatPolicies.reasonSearchHintThreshold, 0.12, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.reasonArtistAffinityThreshold, 35.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.reasonSeedSimilarityThreshold, 70.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownDownload, 100.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownFavorite, 85.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.knownPlaylist, 72.0, accuracy: 1e-12)

        // 搜索提示 0.12 边界
        let atSearch = HeartbeatProfile(searchHints: [HeartbeatSearchHint(keyword: "晴天", weight: 0.12)])
        assertReason(jay, profile: atSearch, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .search, "晴天")
        let belowSearch = HeartbeatProfile(searchHints: [HeartbeatSearchHint(keyword: "晴天", weight: 0.1199)])
        assertReason(jay, profile: belowSearch, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .explore, "")

        // 常听歌手 35 边界（artistAff = min(1, value) * 100）
        let atArtist = HeartbeatProfile(artist: ["周杰伦": 0.35])
        assertReason(jay, profile: atArtist, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .artist, "周杰伦")
        let belowArtist = HeartbeatProfile(artist: ["周杰伦": 0.3499])
        assertReason(jay, profile: belowArtist, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .explore, "")
        // 阈值上方的歌手（0.5）也走 artist；被封顶到 100
        let highArtist = HeartbeatProfile(artist: ["周杰伦": 1.5])
        assertReason(jay, profile: highArtist, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .artist, "周杰伦")
        let highScore = HeartbeatRanker.score(track: jay,
                                              profile: HeartbeatProfile(artist: ["周杰伦": 1.5], lastPlayed: [jay.id: now]),
                                              seed: nil, downloaded: false, favorited: false,
                                              playlistName: nil, priorIndex: 10)
        XCTAssertEqual(highScore.score, 0.26 * 100, accuracy: 1e-9)

        // 种子相似度 70 边界：两对真实曲目，cosine 略低于/略高于 0.70
        let belowSeed = makeTrack("s1", title: "abcdabce", artists: ["那英"])
        let belowTrack = makeTrack("s2", title: "abcdabcd", artists: ["张惠妹"])
        let belowSim = HeartbeatProfileRules.cosine(
            HeartbeatProfileRules.features(belowSeed),
            HeartbeatProfileRules.features(belowTrack)
        ) * 100
        XCTAssertGreaterThan(belowSim, 69.0)
        XCTAssertLessThan(belowSim, 70.0)
        XCTAssertEqual(belowSim, 69.93996651406947, accuracy: 1e-9)
        assertReason(belowTrack, profile: HeartbeatProfile(), seed: belowSeed,
                     downloaded: false, favorited: false, playlistName: nil, .explore, "")

        let aboveSeed = makeTrack("s3", title: "abcdef", artists: ["Imagine Dragons"])
        let aboveTrack = makeTrack("s4", title: "abcdefg", artists: ["Linkin Park"])
        let aboveSim = HeartbeatProfileRules.cosine(
            HeartbeatProfileRules.features(aboveSeed),
            HeartbeatProfileRules.features(aboveTrack)
        ) * 100
        XCTAssertGreaterThan(aboveSim, 70.0)
        XCTAssertLessThan(aboveSim, 71.0)
        XCTAssertEqual(aboveSim, 70.03892132633235, accuracy: 1e-9)
        assertReason(aboveTrack, profile: HeartbeatProfile(), seed: aboveSeed,
                     downloaded: false, favorited: false, playlistName: nil, .seed, "abcdef")

        // 完全同曲：seedSim=100 → seed，detail 为 seed 歌名
        assertReason(jay, profile: HeartbeatProfile(), seed: jay,
                     downloaded: false, favorited: false, playlistName: nil, .seed, "晴天")
    }

    // MARK: - 4. 理由不撒谎（无证据不出现对应理由）

    func testReasonNeverClaimsAbsentEvidence() {
        let jay = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let empty = HeartbeatProfile()

        // 无任何证据 → 探索
        assertReason(jay, profile: empty, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .explore, "")
        let exploreText = text(jay, profile: empty, seed: nil, downloaded: false, favorited: false,
                               playlistName: nil)
        XCTAssertEqual(exploreText, "为你探索")
        XCTAssertFalse(exploreText.contains("下载"))
        XCTAssertFalse(exploreText.contains("收藏"))
        XCTAssertFalse(exploreText.contains("导入"))
        XCTAssertFalse(exploreText.contains("搜过"))
        XCTAssertFalse(exploreText.contains("常听"))
        XCTAssertFalse(exploreText.contains("同风格"))
        XCTAssertFalse(exploreText.contains("热歌榜"))

        // 仅下载：不出现收藏/导入/搜索/常听/同风格/热榜字面量
        assertReason(jay, profile: empty, seed: nil, downloaded: true, favorited: false,
                     playlistName: nil, .download, "周杰伦")
        let downloadText = text(jay, profile: empty, seed: nil, downloaded: true, favorited: false,
                                playlistName: nil)
        XCTAssertEqual(downloadText, "你下载过 周杰伦 的歌")
        XCTAssertFalse(downloadText.contains("收藏"))
        XCTAssertFalse(downloadText.contains("导入"))
        XCTAssertFalse(downloadText.contains("搜过"))
        XCTAssertFalse(downloadText.contains("常听"))
        XCTAssertFalse(downloadText.contains("同风格"))
        XCTAssertFalse(downloadText.contains("热歌榜"))

        // 仅收藏
        assertReason(jay, profile: empty, seed: nil, downloaded: false, favorited: true,
                     playlistName: nil, .favorite, "周杰伦")
        let favoriteText = text(jay, profile: empty, seed: nil, downloaded: false, favorited: true,
                                playlistName: nil)
        XCTAssertEqual(favoriteText, "你收藏过 周杰伦")
        XCTAssertFalse(favoriteText.contains("下载"))
        XCTAssertFalse(favoriteText.contains("导入"))
        XCTAssertFalse(favoriteText.contains("热歌榜"))

        // 仅导入歌单
        assertReason(jay, profile: empty, seed: nil, downloaded: false, favorited: false,
                     playlistName: "我的歌单", .playlist, "我的歌单")
        let playlistText = text(jay, profile: empty, seed: nil, downloaded: false, favorited: false,
                                playlistName: "我的歌单")
        XCTAssertEqual(playlistText, "来自你导入的《我的歌单》")
        XCTAssertFalse(playlistText.contains("下载"))
        XCTAssertFalse(playlistText.contains("收藏"))
        XCTAssertFalse(playlistText.contains("热歌榜"))

        // 仅搜索
        let searchProfile = HeartbeatProfile(searchHints: [HeartbeatSearchHint(keyword: "晴天", weight: 0.5)])
        assertReason(jay, profile: searchProfile, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .search, "晴天")
        let searchText = text(jay, profile: searchProfile, seed: nil, downloaded: false,
                              favorited: false, playlistName: nil)
        XCTAssertEqual(searchText, "搜过「晴天」")
        XCTAssertFalse(searchText.contains("下载"))
        XCTAssertFalse(searchText.contains("收藏"))
        XCTAssertFalse(searchText.contains("导入"))
        XCTAssertFalse(searchText.contains("常听"))
        XCTAssertFalse(searchText.contains("同风格"))
        XCTAssertFalse(searchText.contains("热歌榜"))

        // 仅常听歌手
        let artistProfile = HeartbeatProfile(artist: ["周杰伦": 1.0])
        assertReason(jay, profile: artistProfile, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, .artist, "周杰伦")
        let artistText = text(jay, profile: artistProfile, seed: nil, downloaded: false,
                              favorited: false, playlistName: nil)
        XCTAssertEqual(artistText, "因为你常听 周杰伦")
        XCTAssertFalse(artistText.contains("下载"))
        XCTAssertFalse(artistText.contains("收藏"))
        XCTAssertFalse(artistText.contains("导入"))
        XCTAssertFalse(artistText.contains("搜过"))
        XCTAssertFalse(artistText.contains("同风格"))
        XCTAssertFalse(artistText.contains("热歌榜"))

        // 仅种子
        assertReason(jay, profile: empty, seed: jay, downloaded: false, favorited: false,
                     playlistName: nil, .seed, "晴天")
        let seedText = text(jay, profile: empty, seed: jay, downloaded: false, favorited: false,
                            playlistName: nil)
        XCTAssertEqual(seedText, "和《晴天》同风格")
        XCTAssertFalse(seedText.contains("下载"))
        XCTAssertFalse(seedText.contains("收藏"))
        XCTAssertFalse(seedText.contains("导入"))
        XCTAssertFalse(seedText.contains("搜过"))
        XCTAssertFalse(seedText.contains("常听"))
        XCTAssertFalse(seedText.contains("热歌榜"))

        // 仅热榜
        assertReason(jay, profile: empty, seed: nil, downloaded: false, favorited: false,
                     playlistName: nil, chartRank: 5, .hot, "5")
        let hotText = text(jay, profile: empty, seed: nil, downloaded: false, favorited: false,
                           playlistName: nil, chartRank: 5)
        XCTAssertEqual(hotText, "热歌榜第 5 名")
        XCTAssertFalse(hotText.contains("下载"))
        XCTAssertFalse(hotText.contains("收藏"))
        XCTAssertFalse(hotText.contains("导入"))
        XCTAssertFalse(hotText.contains("搜过"))
        XCTAssertFalse(hotText.contains("常听"))
        XCTAssertFalse(hotText.contains("同风格"))

        // 空歌手：detail 为空 → 文案回退；不会凭空出现「常听」
        let noArtist = makeTrack("t2", title: "无歌手", artists: [])
        assertReason(noArtist, profile: empty, seed: nil, downloaded: true, favorited: false,
                     playlistName: nil, .download, "")
        XCTAssertEqual(text(noArtist, profile: empty, seed: nil, downloaded: true, favorited: false,
                            playlistName: nil), "你下载过的歌")
        assertReason(noArtist, profile: empty, seed: nil, downloaded: false, favorited: true,
                     playlistName: nil, .favorite, "")
        XCTAssertEqual(text(noArtist, profile: empty, seed: nil, downloaded: false, favorited: true,
                            playlistName: nil), "你收藏过的歌")
        assertReason(noArtist, profile: empty, seed: nil,
                     downloaded: false, favorited: false, playlistName: nil, .explore, "")
        XCTAssertEqual(text(noArtist, profile: empty, seed: nil,
                            downloaded: false, favorited: false, playlistName: nil), "为你探索")
    }

    // MARK: - 5. priorIndex 与 freshness

    func testPriorIndexAndFreshness() {
        let jay = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let stale = HeartbeatProfile(lastPlayed: [jay.id: now])
        let fresh = HeartbeatProfile()

        // priorIndex 0..10 每步 -0.48 分；负值按 0；到 10 后归零
        for priorIndex in 0...10 {
            let expectedPrior = max(0.0, 60.0 - Double(priorIndex) * 6.0)
            let scored = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                               downloaded: false, favorited: false,
                                               playlistName: nil, priorIndex: priorIndex)
            XCTAssertEqual(scored.score, 0.08 * expectedPrior, accuracy: 1e-9, "priorIndex=\(priorIndex)")
        }
        let negative = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                             downloaded: false, favorited: false,
                                             playlistName: nil, priorIndex: -4)
        let zero = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                         downloaded: false, favorited: false,
                                         playlistName: nil, priorIndex: 0)
        XCTAssertEqual(negative.score, zero.score, accuracy: 1e-12)
        XCTAssertEqual(zero.score, 0.08 * 60, accuracy: 1e-9)

        // freshness：未在 lastPlayed → 100（+8 分）；在 → 0
        let unplayed = HeartbeatRanker.score(track: jay, profile: fresh, seed: nil,
                                             downloaded: false, favorited: false,
                                             playlistName: nil, priorIndex: 10)
        let played = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                           downloaded: false, favorited: false,
                                           playlistName: nil, priorIndex: 10)
        XCTAssertEqual(unplayed.score, 0.08 * 100, accuracy: 1e-9)
        XCTAssertEqual(played.score, 0.0, accuracy: 1e-9)
        XCTAssertEqual(unplayed.score - played.score, 0.08 * 100, accuracy: 1e-9)

        // 未播曲 + 高 priorIndex 可被「刚播过」拉开 8 分
        let freshLowPrior = HeartbeatRanker.score(track: jay, profile: fresh, seed: nil,
                                                  downloaded: false, favorited: false,
                                                  playlistName: nil, priorIndex: 3)
        let staleLowPrior = HeartbeatRanker.score(track: jay, profile: stale, seed: nil,
                                                  downloaded: false, favorited: false,
                                                  playlistName: nil, priorIndex: 3)
        XCTAssertEqual(freshLowPrior.score - staleLowPrior.score, 0.08 * 100, accuracy: 1e-9)
    }

    // MARK: - 6. 冷启动热榜排序（T3/T9：空画像 rank 1 最高）

    func testColdStartHotPoolScoreRanksTopFirst() {
        let chart = (1...5).map { index in
            makeTrack("hot\(index)", title: "热歌\(index)", artists: ["歌手\(index)"])
        }
        let entries = HeartbeatRanker.hotPool(chart)
        XCTAssertEqual(entries.map(\.rank), [1, 2, 3, 4, 5])
        XCTAssertEqual(entries.map(\.track), chart)

        let emptyProfile = HeartbeatProfile()
        let emptyContext = context()

        // 无种子（空画像）：rank 1 分数最高；rank 1 = 0.08*60 + 0.08*100 = 12.8
        var scored: [HeartbeatScored] = []
        for entry in entries {
            let base = HeartbeatRanker.score(
                track: entry.track, profile: emptyProfile, seed: nil,
                downloaded: false, favorited: false, playlistName: nil,
                priorIndex: entry.rank - 1, chartRank: entry.rank
            )
            let factor = HeartbeatRanker.penalty(track: entry.track, context: emptyContext)
            XCTAssertEqual(factor, 1.0, accuracy: 1e-12)
            XCTAssertEqual(base.reason, .hot)
            XCTAssertEqual(base.detail, String(entry.rank))
            scored.append(HeartbeatScored(track: base.track, score: base.score * factor,
                                          reason: base.reason, detail: base.detail))
        }
        let ranked = HeartbeatRanker.sortedByScore(scored)
        XCTAssertEqual(ranked.map(\.track), chart)
        XCTAssertEqual(ranked.map(\.detail), ["1", "2", "3", "4", "5"])
        XCTAssertEqual(ranked.first!.score, 12.8, accuracy: 1e-9)
        XCTAssertEqual(ranked[1].score, 12.32, accuracy: 1e-9)
        for index in 1..<ranked.count {
            XCTAssertGreaterThan(ranked[index - 1].score, ranked[index].score, "rank \(index)")
        }
        // 首条可播 pick 的理由是官方名次
        let firstPick = HeartbeatPick(track: ranked[0].track, reason: ranked[0].reason,
                                      detail: ranked[0].detail, score: ranked[0].score,
                                      channel: .hot, chartRank: 1)
        XCTAssertEqual(firstPick.reasonText, "热歌榜第 1 名")

        // 有种子但与热歌无歌手/标签/歌名重叠：seedSim 对所有热歌相同，rank 1 仍最高
        let seed = makeTrack("seed", title: "种子", artists: ["种子歌手"])
        var withSeed: [HeartbeatScored] = []
        for entry in entries {
            let base = HeartbeatRanker.score(
                track: entry.track, profile: emptyProfile, seed: seed,
                downloaded: false, favorited: false, playlistName: nil,
                priorIndex: entry.rank - 1, chartRank: entry.rank
            )
            withSeed.append(base)
        }
        let rankedWithSeed = HeartbeatRanker.sortedByScore(withSeed)
        XCTAssertEqual(rankedWithSeed.map(\.track), chart)
        XCTAssertGreaterThan(rankedWithSeed[0].score, rankedWithSeed[1].score)
        XCTAssertEqual(rankedWithSeed[0].reason, .hot)
        XCTAssertEqual(HeartbeatPolicies.hotBaseScore, 100.0, accuracy: 1e-12)
    }

    // MARK: - 7. 硬过滤：本会话已播 / 不感兴趣歌曲 / 已在队列

    func testSessionPlayedHardExcluded() {
        let track = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let other = makeTrack("b1", title: "乙的歌", artists: ["乙"])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: context()), 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(
            track: track, context: context(sessionPlayed: [track.id])), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(
            track: track, context: context(sessionPlayed: [other.id])), 1.0, accuracy: 1e-12)
        // 硬 0 压过其它所有惩罚因子
        let heavy = context(sessionPlayed: [track.id], recentArtists: ["甲", "甲"],
                            recentTags: ["欧美"], dislikedArtists: ["甲"], seen7d: [track.id])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: heavy), 0.0, accuracy: 1e-12)
    }

    func testDislikedSongHardExcluded() {
        let track = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let other = makeTrack("b1", title: "乙的歌", artists: ["乙"])
        XCTAssertEqual(HeartbeatRanker.penalty(
            track: track, context: context(dislikedSongs: [track.id])), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(
            track: track, context: context(dislikedSongs: [other.id])), 1.0, accuracy: 1e-12)
        let heavy = context(recentArtists: ["甲"], dislikedSongs: [track.id],
                            dislikedArtists: ["甲"], seen7d: [track.id])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: heavy), 0.0, accuracy: 1e-12)
    }

    func testQueuedTrackExcluded() {
        let track = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let other = makeTrack("b1", title: "乙的歌", artists: ["乙"])
        XCTAssertEqual(HeartbeatRanker.penalty(
            track: track, context: context(queuedIDs: [track.id])), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(
            track: track, context: context(queuedIDs: [other.id])), 1.0, accuracy: 1e-12)
        let heavy = context(queuedIDs: [track.id], recentArtists: ["甲"],
                            dislikedArtists: ["甲"], seen7d: [track.id])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: heavy), 0.0, accuracy: 1e-12)
    }

    // MARK: - 8. 同歌手连播（最近 1 首 ×0.30；最近 2 首都是 → 0）

    func testSameArtistAsLastOnePenalized() {
        let a = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let b = makeTrack("b1", title: "乙的歌", artists: ["乙"])
        // 仅最近 1 首是甲（前一首是乙）→ ×0.30
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["乙", "甲"])),
                       HeartbeatPolicies.sameArtistLastFactor, accuracy: 1e-12)
        // 只有 1 项且就是甲 → ×0.30
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["甲"])),
                       0.30, accuracy: 1e-12)
        // 最近 1 首是乙，甲只在倒数第 2 位 → 不罚（不连 2 首即可，允许甲-乙-甲）
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["甲", "乙"])),
                       1.0, accuracy: 1e-12)
        // 最近 1 首是甲，但候选是乙 → 不罚
        XCTAssertEqual(HeartbeatRanker.penalty(track: b, context: context(recentArtists: ["甲"])),
                       1.0, accuracy: 1e-12)
        // 没有历史 → 不罚
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context()), 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.sameArtistLastFactor, 0.30, accuracy: 1e-12)
    }

    func testSameArtistAsLastTwoHardExcluded() {
        let a = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let b = makeTrack("b1", title: "乙的歌", artists: ["乙"])
        // 最近 2 首都是甲 → 候选甲硬 0（保证不连 3 首同歌手）
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["甲", "甲"])),
                       0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["乙", "甲", "甲"])),
                       0.0, accuracy: 1e-12)
        // 最近 2 首都是甲，但候选是乙 → 不罚
        XCTAssertEqual(HeartbeatRanker.penalty(track: b, context: context(recentArtists: ["甲", "甲"])),
                       1.0, accuracy: 1e-12)
        // 甲-甲-乙：再选甲时最近 2 首是甲/乙，不是两首甲 → 不罚（窗口内 2 次 < 3）
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["甲", "甲", "乙"])),
                       1.0, accuracy: 1e-12)
        // 甲-乙-甲：最近 2 首是乙/甲，只有最近 1 首是甲 → ×0.30（窗口内 2 次 < 3）
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: ["甲", "乙", "甲"])),
                       0.30, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.sameArtistRecentWindow, 2)
    }

    // MARK: - 9. 最近 20 首窗口内同歌手 >= 3 → 0

    func testRecentArtistWindowExclusion() {
        let a = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let b = makeTrack("b1", title: "乙的歌", artists: ["乙"])
        XCTAssertEqual(HeartbeatPolicies.artistWindowSize, 20)
        XCTAssertEqual(HeartbeatPolicies.sameArtistWindowLimit, 3)

        func window(count: Int, positions: [Int]) -> [String] {
            var out = [String](repeating: "乙", count: count)
            for position in positions { out[position] = "甲" }
            return out
        }

        // 最近 20 首内甲出现 3 次（末尾是乙，避免 last-two/last-one 干扰）→ 0
        let threeIn20 = window(count: 20, positions: [0, 1, 10])
        XCTAssertEqual(threeIn20.last, "乙")
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: threeIn20)),
                       0.0, accuracy: 1e-12)
        // 仅 2 次 → 不触发窗口排除、也不触发 last-one/last-two → 1.0
        let twoIn20 = window(count: 20, positions: [0, 1])
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: twoIn20)),
                       1.0, accuracy: 1e-12)
        // 窗口边界：21 项里第 0 项在窗口外；suffix(20) 内只有 2 次 → 1.0
        let boundaryOutside = window(count: 21, positions: [0, 1, 10])
        let boundaryOutsideResult = HeartbeatRanker.penalty(track: a,
                                                            context: context(recentArtists: boundaryOutside))
        XCTAssertEqual(boundaryOutsideResult, 1.0, accuracy: 1e-12)
        // 21 项里第 0 项在窗口外，但在 suffix(20) 内出现 2 次且倒数第 2 位是甲：仍不触发 ≥3 与 last-two
        let boundarySecondLast = window(count: 21, positions: [0, 10, 19])
        XCTAssertEqual(boundarySecondLast.last, "乙")
        let boundarySecondLastResult = HeartbeatRanker.penalty(track: a,
                                                               context: context(recentArtists: boundarySecondLast))
        XCTAssertEqual(boundarySecondLastResult, 1.0, accuracy: 1e-12)
        // 20 项内 3 次且倒数第 2 位是甲但不连续 → 仍 0（窗口规则独立生效）
        let lastSecond = window(count: 20, positions: [0, 10, 19])
        XCTAssertEqual(HeartbeatRanker.penalty(track: a, context: context(recentArtists: lastSecond)),
                       0.0, accuracy: 1e-12)
        // 候选乙在窗口内出现 17 次 → 同样 0；未出现过的丙不受影响 → 1.0
        let c = makeTrack("c1", title: "丙的歌", artists: ["丙"])
        XCTAssertEqual(HeartbeatRanker.penalty(track: b, context: context(recentArtists: threeIn20)),
                       0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: c, context: context(recentArtists: threeIn20)),
                       1.0, accuracy: 1e-12)
    }

    // MARK: - 10. seen7d ×0.15 / 不感兴趣歌手 ×0.15 / 标签断裂 ×0.55

    func testSeen7dPenalized() {
        let track = makeTrack("j1", title: "晴天", artists: ["周杰伦"])
        let other = makeTrack("e1", title: "十年", artists: ["陈奕迅"])
        XCTAssertEqual(HeartbeatPolicies.seen7dFactor, 0.15, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: context(seen7d: [track.id])),
                       0.15, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: context(seen7d: [other.id])),
                       1.0, accuracy: 1e-12)
        // 与不感兴趣歌手叠加：0.15 * 0.15
        let both = context(dislikedArtists: ["周杰伦"], seen7d: [track.id])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: both),
                       0.15 * 0.15, accuracy: 1e-12)
        // 与标签断裂叠加：0.15 * 0.55
        let tagBreak = context(recentTags: ["民谣"], seen7d: [track.id])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: tagBreak),
                       0.15 * 0.55, accuracy: 1e-12)
    }

    func testDislikedArtistPenalized() {
        let track = makeTrack("j1", title: "晴天", artists: ["周杰伦"])
        let other = makeTrack("e1", title: "十年", artists: ["陈奕迅"])
        XCTAssertEqual(HeartbeatPolicies.dislikedArtistFactor, 0.15, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: track,
                                               context: context(dislikedArtists: ["周杰伦"])),
                       0.15, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: track,
                                               context: context(dislikedArtists: ["陈奕迅"])),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: other,
                                               context: context(dislikedArtists: ["周杰伦"])),
                       1.0, accuracy: 1e-12)
        // 主歌手按 trim + 简繁折叠后与 dislikedArtists 的规范键匹配（引擎存入 primarySinger）
        let traditional = makeTrack("j2", title: "稻香", artists: [" 周杰倫 "])
        XCTAssertEqual(HeartbeatRanker.penalty(track: traditional,
                                               context: context(dislikedArtists: ["周杰伦"])),
                       0.15, accuracy: 1e-12)
        let spaced = makeTrack("j3", title: "七里香", artists: [" 周杰伦 "])
        XCTAssertEqual(HeartbeatRanker.penalty(track: spaced,
                                               context: context(dislikedArtists: ["周杰伦"])),
                       0.15, accuracy: 1e-12)
    }

    func testDisjointTagsPenalized() {
        let jay = makeTrack("j1", title: "晴天", artists: ["周杰伦"])
        XCTAssertEqual(HeartbeatPolicies.tagBreakFactor, 0.55, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: jay, context: context(recentTags: ["民谣"])),
                       0.55, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: jay, context: context(recentTags: ["华语流行"])),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: jay, context: context(recentTags: ["R&B", "中国风"])),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: jay, context: context(recentTags: ["民谣", "中国风"])),
                       1.0, accuracy: 1e-12)
        // 空 recentTags 不罚
        XCTAssertEqual(HeartbeatRanker.penalty(track: jay, context: context(recentTags: [])),
                       1.0, accuracy: 1e-12)
        // 未知歌手回退语言标签：华语 vs 欧美 断裂
        let unknown = makeTrack("u1", title: "未知", artists: ["测试歌手"])
        XCTAssertEqual(HeartbeatRanker.penalty(track: unknown, context: context(recentTags: ["欧美"])),
                       0.55, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatRanker.penalty(track: unknown, context: context(recentTags: ["华语"])),
                       1.0, accuracy: 1e-12)
        // 同歌手 ×0.30 与标签断裂 ×0.55 叠加
        let combined = context(recentArtists: ["周杰伦"], recentTags: ["民谣"])
        XCTAssertEqual(HeartbeatRanker.penalty(track: jay, context: combined),
                       0.30 * 0.55, accuracy: 1e-12)
    }

    func testPenaltyFactorsCombine() {
        // 甲（华语，tags={华语}）：不感兴趣歌手 ×0.15、最近 1 首同歌手 ×0.30、seen7d ×0.15、标签断裂 ×0.55
        let track = makeTrack("a1", title: "甲的歌", artists: ["甲"])
        let ctx = context(recentArtists: ["乙", "甲"], recentTags: ["欧美"],
                          dislikedArtists: ["甲"], seen7d: [track.id])
        let expected = 0.15 * 0.30 * 0.15 * 0.55
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: ctx), expected, accuracy: 1e-12)
        XCTAssertEqual(expected, 0.0037125, accuracy: 1e-12)

        // 最近 2 首同歌手 + 窗口 >=3 都指向 0：即使其它因子再轻也硬 0
        let hard = context(recentArtists: ["甲", "甲"], recentTags: ["华语"])
        XCTAssertEqual(HeartbeatRanker.penalty(track: track, context: hard), 0.0, accuracy: 1e-12)
    }

    // MARK: - 11. MMR 多样性

    func testDiversifyPenalizesRecentSimilar() {
        XCTAssertEqual(HeartbeatPolicies.mmrPenaltyPerSim, 22.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.mmrRecentWindow, 5)
        XCTAssertEqual(HeartbeatPolicies.shortlistPrefix, 14)
        XCTAssertEqual(HeartbeatPolicies.shortlistLimit, 3)

        let recent = makeTrack("r1", title: "晴天", artists: ["周杰伦"])
        // X 与 recent 完全相同（cos=1）→ 100 - 22 = 78；Y（Adele）与 recent 无共同特征（cos=0）→ 不加不减
        let x = HeartbeatScored(track: makeTrack("x1", title: "晴天", artists: ["周杰伦"]),
                                score: 100, reason: .artist, detail: "周杰伦")
        let y = HeartbeatScored(track: makeTrack("y1", title: "Hello", artists: ["Adele"]),
                                score: 78.5, reason: .search, detail: "Hello")
        XCTAssertEqual(HeartbeatProfileRules.cosine(
            HeartbeatProfileRules.features(recent), HeartbeatProfileRules.features(y.track)), 0.0,
            accuracy: 1e-12)
        let similarPick = HeartbeatRanker.diversify([x, y], limit: 1, recent: [recent])
        XCTAssertEqual(similarPick.map(\.track.id), [y.track.id])
        let bothPick = HeartbeatRanker.diversify([x, y], limit: 2, recent: [recent])
        XCTAssertEqual(bothPick.map(\.track.id), [y.track.id, x.track.id])
        // 没有最近历史 → 纯按分数
        let noPenalty = HeartbeatRanker.diversify([x, y], limit: 1, recent: [])
        XCTAssertEqual(noPenalty.map(\.track.id), [x.track.id])
        // 78.0 恰好等于 100 - 22：同分时保序（先出现的 X 胜出）→ 钉住惩罚为 22（不是 >22）
        let tied = HeartbeatScored(track: makeTrack("y2", title: "Hello", artists: ["Adele"]),
                                   score: 78.0, reason: .search, detail: "Hello")
        let tiePick = HeartbeatRanker.diversify([x, tied], limit: 1, recent: [recent])
        XCTAssertEqual(tiePick.map(\.track.id), [x.track.id])

        // recent 只用最近 5 首：最早的 1 首（与 X 相同）不计入 MMR
        let others = (1...5).map { index in
            makeTrack("o\(index)", title: "X\(index)", artists: ["测试歌手\(index)"])
        }
        let sixRecent = [recent] + others
        XCTAssertEqual(sixRecent.count, 6)
        let windowPick = HeartbeatRanker.diversify([x, y], limit: 1, recent: sixRecent)
        XCTAssertEqual(windowPick.map(\.track.id), [x.track.id])

        // 空 pool / limit 边界
        XCTAssertTrue(HeartbeatRanker.diversify([], limit: 3, recent: [recent]).isEmpty)
        XCTAssertTrue(HeartbeatRanker.diversify([x, y], limit: 0, recent: [recent]).isEmpty)
        XCTAssertTrue(HeartbeatRanker.diversify([x, y], limit: -2, recent: [recent]).isEmpty)
        // limit 截断与稳定 tie-break
        let a = HeartbeatScored(track: makeTrack("a", title: "A", artists: ["甲"]), score: 50,
                                reason: .explore, detail: "")
        let b = HeartbeatScored(track: makeTrack("b", title: "B", artists: ["乙"]), score: 50,
                                reason: .explore, detail: "")
        let c = HeartbeatScored(track: makeTrack("c", title: "C", artists: ["丙"]), score: 50,
                                reason: .explore, detail: "")
        let tieOrder = HeartbeatRanker.diversify([a, b, c], limit: 3, recent: [])
        XCTAssertEqual(tieOrder.map(\.track.id), [a.track.id, b.track.id, c.track.id])
        let truncated = HeartbeatRanker.diversify([a, b, c], limit: 2, recent: [])
        XCTAssertEqual(truncated.map(\.track.id), [a.track.id, b.track.id])
    }

    func testSortedByScoreIsStable() {
        let a = HeartbeatScored(track: makeTrack("a", title: "A", artists: ["甲"]), score: 5,
                                reason: .explore, detail: "")
        let b = HeartbeatScored(track: makeTrack("b", title: "B", artists: ["乙"]), score: 7,
                                reason: .explore, detail: "")
        let c = HeartbeatScored(track: makeTrack("c", title: "C", artists: ["丙"]), score: 5,
                                reason: .explore, detail: "")
        let d = HeartbeatScored(track: makeTrack("d", title: "D", artists: ["丁"]), score: 7,
                                reason: .explore, detail: "")
        let sorted = HeartbeatRanker.sortedByScore([a, b, c, d])
        XCTAssertEqual(sorted.map(\.track.id), [b.track.id, d.track.id, a.track.id, c.track.id])
        XCTAssertTrue(HeartbeatRanker.sortedByScore([]).isEmpty)
    }

    // MARK: - 12. 候选池过滤：studio + 同歌手上限 2 + 不邻接 + limit

    func testPoolFilterStudioArtistLimitAndNonAdjacent() {
        XCTAssertEqual(HeartbeatPolicies.candidatePerArtistLimit, 2)

        // studio 过滤：Live/现场/伴奏/翻唱/Remix/剪辑全部剔除，只留 studio
        let mixedVersions = [
            makeTrack("v1", title: "晴天 (Live)", artists: ["周杰伦"]),
            makeTrack("v2", title: "晴天 现场版", artists: ["周杰伦"]),
            makeTrack("v3", title: "晴天 伴奏", artists: ["周杰伦"]),
            makeTrack("v4", title: "晴天 翻唱", artists: ["周杰伦"]),
            makeTrack("v5", title: "晴天 Remix", artists: ["周杰伦"]),
            makeTrack("v6", title: "晴天 剪辑", artists: ["周杰伦"]),
            makeTrack("s1", title: "晴天", artists: ["周杰伦"]),
        ]
        let studioOnly = HeartbeatRanker.poolFilter(mixedVersions, limit: 40)
        XCTAssertEqual(studioOnly.map(\.id), [mixedVersions[6].id])

        // 同歌手上限 2（不邻接）
        let a1 = makeTrack("a1", title: "A1", artists: ["A"])
        let a2 = makeTrack("a2", title: "A2", artists: ["A"])
        let a3 = makeTrack("a3", title: "A3", artists: ["A"])
        let a4 = makeTrack("a4", title: "A4", artists: ["A"])
        let b1 = makeTrack("b1", title: "B1", artists: ["B"])
        let b2 = makeTrack("b2", title: "B2", artists: ["B"])
        let c1 = makeTrack("c1", title: "C1", artists: ["C"])

        let capped = HeartbeatRanker.poolFilter([a1, b1, a2, b2, a3], limit: 40)
        XCTAssertEqual(capped.map(\.id), [a1.id, b1.id, a2.id, b2.id])
        let adjacent = HeartbeatRanker.poolFilter([a1, a2, b1, a3, c1, a4], limit: 40)
        XCTAssertEqual(adjacent.map(\.id), [a1.id, b1.id, a3.id, c1.id])
        // 因「邻接」被跳过的 A2/A3 不消耗 A 的 2 首配额；A1/A4 在输出里共 2 首
        let quotaNotConsumedBySkips = HeartbeatRanker.poolFilter([a1, a2, a3, b1, a4], limit: 40)
        XCTAssertEqual(quotaNotConsumedBySkips.map(\.id), [a1.id, b1.id, a4.id])

        // limit 截断 / 边界
        let limited = HeartbeatRanker.poolFilter([a1, b1, a2, b2, a3], limit: 2)
        XCTAssertEqual(limited.map(\.id), [a1.id, b1.id])
        XCTAssertTrue(HeartbeatRanker.poolFilter([a1, b1], limit: 0).isEmpty)
        XCTAssertTrue(HeartbeatRanker.poolFilter([a1, b1], limit: -1).isEmpty)
        XCTAssertTrue(HeartbeatRanker.poolFilter([], limit: 10).isEmpty)
        XCTAssertEqual(HeartbeatRanker.poolFilter([a1, b1, a2, b2, a3], limit: 5).map(\.id),
                       [a1.id, b1.id, a2.id, b2.id])

        // 主歌手 trim + 简繁折叠：周杰伦/周杰倫 共用配额
        let jay1 = makeTrack("j1", title: "歌1", artists: ["周杰伦"])
        let e1 = makeTrack("e1", title: "歌2", artists: ["陈奕迅"])
        let jay2 = makeTrack("j2", title: "歌3", artists: ["周杰倫"])
        let e2 = makeTrack("e2", title: "歌4", artists: ["陈奕迅"])
        let jay3 = makeTrack("j3", title: "歌5", artists: [" 周杰伦 "])
        let folded = HeartbeatRanker.poolFilter([jay1, e1, jay2, e2, jay3], limit: 40)
        XCTAssertEqual(folded.map(\.id), [jay1.id, e1.id, jay2.id, e2.id])

        // 被版本过滤的曲目不占歌手配额、也不制造「邻接」
        let liveJay = makeTrack("lj", title: "晴天 (Live)", artists: ["周杰伦"])
        let studioJay = makeTrack("sj", title: "晴天", artists: ["周杰伦"])
        let eason = makeTrack("e", title: "十年", artists: ["陈奕迅"])
        let anotherJay = makeTrack("aj", title: "稻香", artists: ["周杰伦"])
        let filtered = HeartbeatRanker.poolFilter([liveJay, studioJay, eason, anotherJay], limit: 40)
        XCTAssertEqual(filtered.map(\.id), [studioJay.id, eason.id, anotherJay.id])
    }

    // MARK: - 13. 热榜池：官方原序名次（T9）

    func testHotPoolUsesOfficialChartRank() {
        let chart = [
            makeTrack("h0", title: "晴天", artists: ["周杰伦"]),         // rank 1 保留
            makeTrack("h1", title: "稻香", artists: ["周杰伦"]),         // rank 2 邻接跳过
            makeTrack("h2", title: "十年 (Live)", artists: ["陈奕迅"]),  // rank 3 非 studio 跳过
            makeTrack("h3", title: "十年", artists: ["陈奕迅"]),         // rank 4 保留
            makeTrack("h4", title: "七里香", artists: ["周杰伦"]),       // rank 5 保留
            makeTrack("h5", title: "夜曲", artists: ["周杰伦"]),         // rank 6 邻接跳过
            makeTrack("h6", title: "浮夸", artists: ["陈奕迅"]),         // rank 7 保留
            makeTrack("h7", title: "青花瓷", artists: ["周杰伦"]),       // rank 8 周杰伦已 2 首跳过
        ]
        let entries = HeartbeatRanker.hotPool(chart)
        XCTAssertEqual(entries.map(\.rank), [1, 4, 5, 7])
        XCTAssertEqual(entries.map(\.track.title), ["晴天", "十年", "七里香", "浮夸"])
        XCTAssertEqual(entries.map(\.track.id), [chart[0].id, chart[3].id, chart[4].id, chart[6].id])

        // 过滤掉前面的行后仍用官方原始名次（不重编号）
        let filteredPrefix = [
            makeTrack("p0", title: "开场 (Live)", artists: ["甲"]),
            makeTrack("p1", title: "十年", artists: ["陈奕迅"]),
            makeTrack("p2", title: "七里香", artists: ["周杰伦"]),
        ]
        let prefixEntries = HeartbeatRanker.hotPool(filteredPrefix)
        XCTAssertEqual(prefixEntries.map(\.rank), [2, 3])
        XCTAssertEqual(prefixEntries.map(\.track.title), ["十年", "七里香"])

        // 只看榜单前 hotSourceSize=60 首：第 61/62 位（index 60/61）即使 studio 也不进池
        var longChart: [DisplayedTrack] = []
        for index in 0..<30 {
            longChart.append(makeTrack("live\(index)", title: "歌\(index) (Live)", artists: ["歌手\(index)"]))
        }
        let onlyStudio = makeTrack("only", title: "唯一", artists: ["唯一歌手"])
        longChart.append(onlyStudio) // index 30 → rank 31
        for index in 31..<60 {
            longChart.append(makeTrack("live\(index)", title: "歌\(index) (Live)", artists: ["歌手\(index)"]))
        }
        longChart.append(makeTrack("tail1", title: "尾1", artists: ["尾歌手1"])) // index 60
        longChart.append(makeTrack("tail2", title: "尾2", artists: ["尾歌手2"])) // index 61
        XCTAssertEqual(longChart.count, 62)
        let longEntries = HeartbeatRanker.hotPool(longChart)
        XCTAssertEqual(longEntries.count, 1)
        XCTAssertEqual(longEntries[0].track, onlyStudio)
        XCTAssertEqual(longEntries[0].rank, 31)
        XCTAssertEqual(HeartbeatPolicies.hotSourceSize, 60)
        XCTAssertEqual(HeartbeatPolicies.hotPoolLimit, 20)

        // 截断 hotPoolLimit=20
        let manyChart = (1...30).map { index in
            makeTrack("c\(index)", title: "热歌\(index)", artists: ["歌手\(index)"])
        }
        let cappedEntries = HeartbeatRanker.hotPool(manyChart)
        XCTAssertEqual(cappedEntries.count, HeartbeatPolicies.hotPoolLimit)
        XCTAssertEqual(cappedEntries.map(\.rank), Array(1...20))
        XCTAssertEqual(cappedEntries.map(\.track.title), (1...20).map { "热歌\($0)" })

        // 同歌手上限 2 与不邻接同样生效
        let a1 = makeTrack("a1", title: "A1", artists: ["A"])
        let a2 = makeTrack("a2", title: "A2", artists: ["A"])
        let a3 = makeTrack("a3", title: "A3", artists: ["A"])
        let b1 = makeTrack("b1", title: "B1", artists: ["B"])
        let c1 = makeTrack("c1", title: "C1", artists: ["C"])
        let quotaEntries = HeartbeatRanker.hotPool([a1, b1, a2, c1, a3])
        XCTAssertEqual(quotaEntries.map(\.rank), [1, 2, 3, 4])
        XCTAssertEqual(quotaEntries.map(\.track.title), ["A1", "B1", "A2", "C1"])
        let adjacentEntries = HeartbeatRanker.hotPool([a1, a2, b1])
        XCTAssertEqual(adjacentEntries.map(\.rank), [1, 3])
        XCTAssertEqual(adjacentEntries.map(\.track.title), ["A1", "B1"])

        XCTAssertTrue(HeartbeatRanker.hotPool([]).isEmpty)
    }

    // MARK: - 14. 旧爱池 48h 新鲜度

    func testIsEligibleForOldLove() {
        XCTAssertEqual(HeartbeatPolicies.oldChannelFreshnessHours, 48.0, accuracy: 1e-12)
        let hour: TimeInterval = 3_600
        // 从未播放 → 有资格
        XCTAssertTrue(HeartbeatRanker.isEligibleForOldLove(lastPlayed: nil, now: now))
        // 47 小时前听过 → 跳过
        XCTAssertFalse(HeartbeatRanker.isEligibleForOldLove(
            lastPlayed: now.addingTimeInterval(-47 * hour), now: now))
        // 47h59m59s → 跳过
        XCTAssertFalse(HeartbeatRanker.isEligibleForOldLove(
            lastPlayed: now.addingTimeInterval(-(48 * hour) + 1), now: now))
        // 恰好 48 小时 → 有资格（旧口径：< 48h 才跳过）
        XCTAssertTrue(HeartbeatRanker.isEligibleForOldLove(
            lastPlayed: now.addingTimeInterval(-48 * hour), now: now))
        XCTAssertTrue(HeartbeatRanker.isEligibleForOldLove(
            lastPlayed: now.addingTimeInterval(-48 * hour - 1), now: now))
        XCTAssertTrue(HeartbeatRanker.isEligibleForOldLove(
            lastPlayed: now.addingTimeInterval(-100 * hour), now: now))
        // 未来时间 → 按刚听过处理（跳过）
        XCTAssertFalse(HeartbeatRanker.isEligibleForOldLove(
            lastPlayed: now.addingTimeInterval(5 * hour), now: now))
    }
}
