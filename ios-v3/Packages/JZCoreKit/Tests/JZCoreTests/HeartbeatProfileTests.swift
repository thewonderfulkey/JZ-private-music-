import XCTest
import Foundation
@testable import JZCore

/// 心动模式画像纯逻辑（FR-HB-002 / S2-2）：五通道权重与软饱和、半衰期、播放质量、
/// 搜索转化与关键词命中、特征/风格表/归一化/top 列表、seen7d、可播判定与 staleness。
final class HeartbeatProfileTests: XCTestCase {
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

    private func at(_ daysAgo: Double) -> Date {
        now.addingTimeInterval(-daysAgo * day)
    }

    private func makeSignals(downloads: [DatedTrack] = [], favorites: [DatedTrack] = [],
                             imports: [HeartbeatImportSignal] = [],
                             searches: [DatedKeyword] = [],
                             plays: [HeartbeatPlayEvent] = []) -> HeartbeatSignals {
        HeartbeatSignals(downloads: downloads, favorites: favorites, imports: imports,
                         searches: searches, plays: plays, now: now)
    }

    private func play(_ track: DisplayedTrack, at date: Date,
                      listened: TimeInterval? = nil) -> HeartbeatPlayEvent {
        HeartbeatPlayEvent(track: track, startedAt: date,
                           listenedSeconds: listened ?? track.duration, completed: true)
    }

    /// `vec["singer:<singer>"] / featureSingerWeight`：单通道单歌手时等于该通道的软饱和 mass。
    private func singerMass(_ profile: HeartbeatProfile, _ singer: String) -> Double {
        (profile.vec["singer:\(singer)"] ?? 0) / HeartbeatPolicies.featureSingerWeight
    }

    private func mass(channelWeight: Double, distinct: Int, knee: Double) -> Double {
        channelWeight * (1 - exp(-Double(distinct) / max(HeartbeatPolicies.kneeFloor, knee)))
    }

    // MARK: - 1. 五通道权重顺序与软饱和（S2-2）

    func testChannelWeightsAndSaturationOrder() {
        // 权重唯一表：下载 1.00 > 收藏 0.80 > 导入 0.70 > 搜索 0.60 > 播放 0.40
        XCTAssertEqual(HeartbeatPolicies.wDownload, 1.00, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wFavorite, 0.80, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wImport, 0.70, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wSearch, 0.60, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.wPlay, 0.40, accuracy: 1e-12)
        XCTAssertGreaterThan(HeartbeatPolicies.wDownload, HeartbeatPolicies.wFavorite)
        XCTAssertGreaterThan(HeartbeatPolicies.wFavorite, HeartbeatPolicies.wImport)
        XCTAssertGreaterThan(HeartbeatPolicies.wImport, HeartbeatPolicies.wSearch)
        XCTAssertGreaterThan(HeartbeatPolicies.wSearch, HeartbeatPolicies.wPlay)

        // knee 与半衰期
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

        // 1 条下载：mass = 1.0 * (1 - exp(-1/5))
        let single = makeTrack("d1", title: "夜曲", artists: ["周杰伦"])
        let one = HeartbeatProfileRules.buildProfile(
            makeSignals(downloads: [DatedTrack(track: single, at: now)])
        )
        XCTAssertEqual(singerMass(one, "周杰伦"), mass(channelWeight: 1.0, distinct: 1, knee: 5.0),
                       accuracy: 1e-12)
        XCTAssertEqual(one.artist["周杰伦"]!, 1.0, accuracy: 1e-12)

        // 软饱和：同通道条数增加，mass 单调递增且永不越权（< W_c）
        var previous = -1.0
        for count in [1, 2, 3, 5, 10, 30] {
            let downloads = (0..<count).map { index in
                DatedTrack(track: makeTrack("d\(index)", title: "歌曲\(index)", artists: ["甲"]), at: now)
            }
            let profile = HeartbeatProfileRules.buildProfile(makeSignals(downloads: downloads))
            let actual = singerMass(profile, "甲")
            XCTAssertEqual(actual, mass(channelWeight: 1.0, distinct: count, knee: 5.0), accuracy: 1e-9,
                           "count=\(count)")
            XCTAssertGreaterThan(actual, previous, "count=\(count)")
            XCTAssertLessThan(actual, HeartbeatPolicies.wDownload)
            previous = actual
        }

        // 30 次播放 vs 3 次下载：下载侧画像重量更大
        let downloadTracks = (0..<3).map { index in
            DatedTrack(track: makeTrack("dl\(index)", title: "下载歌曲\(index)", artists: ["下载歌手"]), at: now)
        }
        let playTracks = (0..<30).map { index in
            play(makeTrack("p\(index)", title: "播放歌曲\(index)", artists: ["播放歌手"]), at: now)
        }
        let mixed = HeartbeatProfileRules.buildProfile(
            makeSignals(downloads: downloadTracks, plays: playTracks)
        )
        let downloadMass = mass(channelWeight: HeartbeatPolicies.wDownload, distinct: 3,
                                knee: HeartbeatPolicies.kneeDownload)
        let playMass = mass(channelWeight: HeartbeatPolicies.wPlay, distinct: 30,
                            knee: HeartbeatPolicies.kneePlay)
        XCTAssertEqual(mixed.artist["下载歌手"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(mixed.artist["播放歌手"]!, playMass / downloadMass, accuracy: 1e-9)
        XCTAssertGreaterThan(mixed.artist["下载歌手"]!, mixed.artist["播放歌手"]!)
        XCTAssertGreaterThan(playMass, 0.25)
        XCTAssertLessThan(playMass, 0.26)

        // 每条通道大量信号时 mass <= W_c（浮点累加容差 1e-9），且逼近 W_c
        let accumulationTolerance = 1e-9
        let manyDownload = HeartbeatProfileRules.buildProfile(makeSignals(
            downloads: (0..<200).map { DatedTrack(track: makeTrack("md\($0)", title: "歌\($0)", artists: ["批量"]), at: now) }
        ))
        XCTAssertLessThanOrEqual(singerMass(manyDownload, "批量"),
                                 HeartbeatPolicies.wDownload + accumulationTolerance)
        XCTAssertGreaterThan(singerMass(manyDownload, "批量"), 0.99)

        let manyFavorite = HeartbeatProfileRules.buildProfile(makeSignals(
            favorites: (0..<200).map { DatedTrack(track: makeTrack("mf\($0)", title: "歌\($0)", artists: ["批量"]), at: now) }
        ))
        XCTAssertLessThanOrEqual(singerMass(manyFavorite, "批量"),
                                 HeartbeatPolicies.wFavorite + accumulationTolerance)
        XCTAssertGreaterThan(singerMass(manyFavorite, "批量"), 0.79)

        let manyImport = HeartbeatProfileRules.buildProfile(makeSignals(
            imports: (0..<500).map {
                HeartbeatImportSignal(track: makeTrack("mi\($0)", title: "歌\($0)", artists: ["批量"]),
                                      playlistName: "歌单", at: now)
            }
        ))
        XCTAssertLessThanOrEqual(singerMass(manyImport, "批量"),
                                 HeartbeatPolicies.wImport + accumulationTolerance)
        XCTAssertGreaterThan(singerMass(manyImport, "批量"), 0.68)

        let manyPlay = HeartbeatProfileRules.buildProfile(makeSignals(
            plays: (0..<200).map { play(makeTrack("mp\($0)", title: "歌\($0)", artists: ["批量"]), at: now) }
        ))
        XCTAssertLessThanOrEqual(singerMass(manyPlay, "批量"),
                                 HeartbeatPolicies.wPlay + accumulationTolerance)
        XCTAssertGreaterThan(singerMass(manyPlay, "批量"), 0.399)

        let manySearch = HeartbeatProfileRules.buildProfile(makeSignals(
            searches: (0..<100).map { DatedKeyword(keyword: "词\($0)", at: now) }
        ))
        let hintTotal = manySearch.searchHints.reduce(0.0) { $0 + $1.weight }
        XCTAssertLessThanOrEqual(hintTotal, HeartbeatPolicies.wSearch + accumulationTolerance)
        XCTAssertGreaterThan(hintTotal, 0.59)
        XCTAssertEqual(manySearch.searchHints.count, 100)
    }

    // MARK: - 2. 五通道都进入画像（导入通道不可缺省）

    func testAllFiveChannelsContributeDistinctFeatures() {
        let song = makeTrack("s1", title: "晴天", artists: ["周杰伦"])

        // 下载
        let downloadMass = mass(channelWeight: HeartbeatPolicies.wDownload, distinct: 1,
                                knee: HeartbeatPolicies.kneeDownload)
        let downloadOnly = HeartbeatProfileRules.buildProfile(
            makeSignals(downloads: [DatedTrack(track: song, at: now)])
        )
        XCTAssertEqual(singerMass(downloadOnly, "周杰伦"), downloadMass, accuracy: 1e-12)
        XCTAssertEqual(downloadOnly.vec["lang:华语"]!, HeartbeatPolicies.featureLanguageWeight * downloadMass,
                       accuracy: 1e-12)
        XCTAssertEqual(downloadOnly.vec["tag:华语流行"]!,
                       HeartbeatPolicies.featureTagWeight * downloadMass, accuracy: 1e-12)
        XCTAssertEqual(downloadOnly.vec["ng:晴天"]!, HeartbeatPolicies.featureBigramWeight * downloadMass,
                       accuracy: 1e-12)
        XCTAssertEqual(downloadOnly.artist["周杰伦"]!, 1.0, accuracy: 1e-12)
        XCTAssertTrue(downloadOnly.searchHints.isEmpty)

        // 收藏
        let favoriteMass = mass(channelWeight: HeartbeatPolicies.wFavorite, distinct: 1,
                                knee: HeartbeatPolicies.kneeFavorite)
        let favoriteOnly = HeartbeatProfileRules.buildProfile(
            makeSignals(favorites: [DatedTrack(track: song, at: now)])
        )
        XCTAssertEqual(singerMass(favoriteOnly, "周杰伦"), favoriteMass, accuracy: 1e-12)
        XCTAssertEqual(favoriteOnly.artist["周杰伦"]!, 1.0, accuracy: 1e-12)
        XCTAssertNotEqual(favoriteMass, downloadMass, accuracy: 1e-6)

        // 导入歌单
        let importMass = mass(channelWeight: HeartbeatPolicies.wImport, distinct: 1,
                              knee: HeartbeatPolicies.kneeImport)
        let importOnly = HeartbeatProfileRules.buildProfile(
            makeSignals(imports: [HeartbeatImportSignal(track: song, playlistName: "我的歌单", at: now)])
        )
        XCTAssertEqual(singerMass(importOnly, "周杰伦"), importMass, accuracy: 1e-12)
        XCTAssertEqual(importOnly.artist["周杰伦"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(importOnly.vec["tag:中国风"]!, HeartbeatPolicies.featureTagWeight * importMass,
                       accuracy: 1e-12)
        XCTAssertGreaterThan(importMass, 0)

        // 播放
        let playMass = mass(channelWeight: HeartbeatPolicies.wPlay, distinct: 1,
                            knee: HeartbeatPolicies.kneePlay)
        let playOnly = HeartbeatProfileRules.buildProfile(
            makeSignals(plays: [play(song, at: now)])
        )
        XCTAssertEqual(singerMass(playOnly, "周杰伦"), playMass, accuracy: 1e-12)
        XCTAssertEqual(playOnly.lastPlayed[song.id], now)
        XCTAssertEqual(playOnly.playCount[song.id], 1)
        XCTAssertTrue(playOnly.seen7d.contains(song.id))

        // 搜索（只进 searchHints + artist；不进 vec）
        let searchMass = mass(channelWeight: HeartbeatPolicies.wSearch, distinct: 1,
                              knee: HeartbeatPolicies.kneeSearch)
        let searchOnly = HeartbeatProfileRules.buildProfile(
            makeSignals(searches: [DatedKeyword(keyword: " 周杰伦 ", at: now)])
        )
        XCTAssertEqual(searchOnly.searchHints, [HeartbeatSearchHint(keyword: "周杰伦", weight: searchMass)])
        XCTAssertTrue(searchOnly.vec.isEmpty)
        // 单歌手：artist 归一化到 1.0；0.6 系数用「搜索 + 下载」混装可观测（见下）
        XCTAssertEqual(searchOnly.artist["周杰伦"]!, 1.0, accuracy: 1e-12)
        XCTAssertFalse(searchOnly.isEmpty)

        // 搜索词按歌手加权 ×0.6：搜索「周杰伦」+ 下载陈奕迅 → 归一化后比例 = 0.6*searchMass / downloadMass
        let weightedSearch = HeartbeatProfileRules.buildProfile(makeSignals(
            downloads: [DatedTrack(track: makeTrack("d1", title: "十年", artists: ["陈奕迅"]), at: now)],
            searches: [DatedKeyword(keyword: "周杰伦", at: now)]
        ))
        let weightedDownloadMass = mass(channelWeight: HeartbeatPolicies.wDownload, distinct: 1,
                                        knee: HeartbeatPolicies.kneeDownload)
        XCTAssertEqual(weightedSearch.artist["陈奕迅"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(weightedSearch.artist["周杰伦"]!,
                       HeartbeatPolicies.searchArtistShareFactor * searchMass / weightedDownloadMass,
                       accuracy: 1e-9)
        XCTAssertEqual(weightedSearch.artist["周杰伦"]!, 0.18899250749241844, accuracy: 1e-9)

        // 五路合起来：vec/artist/lastPlayed/searchHints 都齐全
        let played = makeTrack("s2", title: "夜曲", artists: ["周杰伦"])
        let all = HeartbeatProfileRules.buildProfile(makeSignals(
            downloads: [DatedTrack(track: makeTrack("d1", title: "晴天", artists: ["周杰伦"]), at: now)],
            favorites: [DatedTrack(track: makeTrack("f1", title: "稻香", artists: ["周杰伦"]), at: now)],
            imports: [HeartbeatImportSignal(track: makeTrack("i1", title: "七里香", artists: ["周杰伦"]),
                                            playlistName: "我的歌单", at: now)],
            searches: [DatedKeyword(keyword: "周杰伦", at: now)],
            plays: [play(played, at: now)]
        ))
        let expectedMass = downloadMass + favoriteMass + importMass + playMass
        XCTAssertEqual(singerMass(all, "周杰伦"), expectedMass, accuracy: 1e-9)
        XCTAssertEqual(all.vec["lang:华语"]!, HeartbeatPolicies.featureLanguageWeight * expectedMass,
                       accuracy: 1e-9)
        XCTAssertEqual(all.vec["ng:晴天"]!, HeartbeatPolicies.featureBigramWeight * downloadMass,
                       accuracy: 1e-9)
        XCTAssertEqual(all.vec["ng:稻香"]!, HeartbeatPolicies.featureBigramWeight * favoriteMass,
                       accuracy: 1e-9)
        XCTAssertEqual(all.vec["ng:七里"]!, HeartbeatPolicies.featureBigramWeight * importMass,
                       accuracy: 1e-9)
        XCTAssertEqual(all.vec["ng:里香"]!, HeartbeatPolicies.featureBigramWeight * importMass,
                       accuracy: 1e-9)
        XCTAssertEqual(all.vec["ng:夜曲"]!, HeartbeatPolicies.featureBigramWeight * playMass,
                       accuracy: 1e-9)
        XCTAssertEqual(all.lastPlayed[played.id], now)
        XCTAssertTrue(all.seen7d.contains(played.id))
        XCTAssertEqual(all.searchHints.count, 1)
        XCTAssertEqual(all.artist["周杰伦"]!, 1.0, accuracy: 1e-12)

        // 少掉导入通道时，画像重量恰好少 importMass（证明第五通道不是可缺省项）
        let withoutImport = HeartbeatProfileRules.buildProfile(makeSignals(
            downloads: [DatedTrack(track: makeTrack("d1", title: "晴天", artists: ["周杰伦"]), at: now)],
            favorites: [DatedTrack(track: makeTrack("f1", title: "稻香", artists: ["周杰伦"]), at: now)],
            searches: [DatedKeyword(keyword: "周杰伦", at: now)],
            plays: [play(played, at: now)]
        ))
        XCTAssertEqual(singerMass(all, "周杰伦") - singerMass(withoutImport, "周杰伦"),
                       importMass, accuracy: 1e-9)
    }

    // MARK: - 3. 时间衰减与半衰期

    func testHalfLifeDecay() {
        for halfLife in [60.0, 45.0, 30.0, 10.0, 14.0] {
            XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: 0, halfLifeDays: halfLife), 1.0,
                           accuracy: 1e-12, "halfLife=\(halfLife)")
            XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: halfLife, halfLifeDays: halfLife),
                           0.5, accuracy: 1e-9, "halfLife=\(halfLife)")
            XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: 2 * halfLife, halfLifeDays: halfLife),
                           0.25, accuracy: 1e-9, "halfLife=\(halfLife)")
            XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: 3 * halfLife, halfLifeDays: halfLife),
                           0.125, accuracy: 1e-9, "halfLife=\(halfLife)")
        }
        // 未来时间按 age=0；非法半衰期按 1
        XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: -5, halfLifeDays: 30), 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: 10, halfLifeDays: 0), 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: 10, halfLifeDays: -3), 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.decay(ageDays: 30, halfLifeDays: 60),
                       0.7071067811865476, accuracy: 1e-12)

        // 下载：60 天半衰期 → 0 天与 60 天各一条，权重 1 : 0.5 → 归一化 1 : 0.5
        let downloadFresh = makeTrack("d0", title: "新歌", artists: ["甲"])
        let downloadOld = makeTrack("d60", title: "旧歌", artists: ["乙"])
        let downloads = HeartbeatProfileRules.buildProfile(makeSignals(downloads: [
            DatedTrack(track: downloadFresh, at: now),
            DatedTrack(track: downloadOld, at: at(HeartbeatPolicies.halfLifeDownloadDays)),
        ]))
        XCTAssertEqual(downloads.artist["甲"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(downloads.artist["乙"]!, 0.5, accuracy: 1e-12)

        // 收藏：45 天半衰期
        let favorites = HeartbeatProfileRules.buildProfile(makeSignals(favorites: [
            DatedTrack(track: makeTrack("f0", title: "新歌", artists: ["甲"]), at: now),
            DatedTrack(track: makeTrack("f45", title: "旧歌", artists: ["乙"]),
                       at: at(HeartbeatPolicies.halfLifeFavoriteDays)),
        ]))
        XCTAssertEqual(favorites.artist["甲"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(favorites.artist["乙"]!, 0.5, accuracy: 1e-12)

        // 导入：30 天半衰期
        let imports = HeartbeatProfileRules.buildProfile(makeSignals(imports: [
            HeartbeatImportSignal(track: makeTrack("i0", title: "新歌", artists: ["甲"]),
                                  playlistName: "歌单", at: now),
            HeartbeatImportSignal(track: makeTrack("i30", title: "旧歌", artists: ["乙"]),
                                  playlistName: "歌单", at: at(HeartbeatPolicies.halfLifeImportDays)),
        ]))
        XCTAssertEqual(imports.artist["甲"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(imports.artist["乙"]!, 0.5, accuracy: 1e-12)

        // 播放：14 天半衰期（两条同质量：听完整首）
        let plays = HeartbeatProfileRules.buildProfile(makeSignals(plays: [
            play(makeTrack("p0", title: "新歌", artists: ["甲"]), at: now),
            play(makeTrack("p14", title: "旧歌", artists: ["乙"]), at: at(HeartbeatPolicies.halfLifePlayDays)),
        ]))
        XCTAssertEqual(plays.artist["甲"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(plays.artist["乙"]!, 0.5, accuracy: 1e-12)

        // 搜索：10 天半衰期 → 两条 hint 权重 2 : 1（都未转化、质量 0.5）
        let searches = HeartbeatProfileRules.buildProfile(makeSignals(searches: [
            DatedKeyword(keyword: "新词", at: now),
            DatedKeyword(keyword: "旧词", at: at(HeartbeatPolicies.halfLifeSearchDays)),
        ]))
        XCTAssertEqual(searches.searchHints.count, 2)
        let searchMass = mass(channelWeight: HeartbeatPolicies.wSearch, distinct: 2,
                              knee: HeartbeatPolicies.kneeSearch)
        XCTAssertEqual(searches.searchHints[0].keyword, "新词")
        XCTAssertEqual(searches.searchHints[0].weight, searchMass * 2.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(searches.searchHints[1].keyword, "旧词")
        XCTAssertEqual(searches.searchHints[1].weight, searchMass * 1.0 / 3.0, accuracy: 1e-12)

        // 未来时间按 age=0：与此刻事件等权
        let future = HeartbeatProfileRules.buildProfile(makeSignals(downloads: [
            DatedTrack(track: makeTrack("now", title: "此刻", artists: ["甲"]), at: now),
            DatedTrack(track: makeTrack("future", title: "未来", artists: ["乙"]),
                       at: now.addingTimeInterval(10 * day)),
        ]))
        XCTAssertEqual(future.artist["甲"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(future.artist["乙"]!, 1.0, accuracy: 1e-12)

        // 画像只认 signals.now（固定 2027 年）；若实现偷读系统 Date()，这些比例会错
        XCTAssertEqual(downloads.artist["乙"]!, 0.5, accuracy: 1e-12)
    }

    // MARK: - 4. 播放质量 clamp

    func testPlayQualityClamp() {
        // duration > 1：clamp(listened/duration, 0.3, 1.0)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 0, duration: 200, completed: false),
                       0.3, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 60, duration: 200, completed: false),
                       0.3, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 100, duration: 200, completed: false),
                       0.5, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 180, duration: 200, completed: false),
                       0.9, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 200, duration: 200, completed: false),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 400, duration: 200, completed: true),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: -10, duration: 200, completed: false),
                       0.3, accuracy: 1e-12)
        // 长曲目不看 completed，只看比例
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 30, duration: 200, completed: true),
                       0.3, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 1.0, duration: 1.01, completed: true),
                       1.0 / 1.01, accuracy: 1e-12)

        // 时长 <= 1s：completed ? 1.0 : 0.6
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 0, duration: 1, completed: true),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 0, duration: 1, completed: false),
                       0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 0, duration: 0, completed: true),
                       1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 0, duration: 0, completed: false),
                       0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 10, duration: 0.5, completed: false),
                       0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.playQuality(listened: 0, duration: 1.01, completed: false),
                       0.3, accuracy: 1e-12)

        // 质量进播放通道：0.3 vs 1.0 → 归一化 0.3 : 1.0
        let weak = makeTrack("p1", title: "切歌", artists: ["甲"])
        let full = makeTrack("p2", title: "听完", artists: ["乙"])
        let profile = HeartbeatProfileRules.buildProfile(makeSignals(plays: [
            HeartbeatPlayEvent(track: weak, startedAt: now, listenedSeconds: 10, completed: false),
            HeartbeatPlayEvent(track: full, startedAt: now, listenedSeconds: 200, completed: true),
        ]))
        XCTAssertEqual(profile.artist["乙"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(profile.artist["甲"]!, 0.3, accuracy: 1e-12)
    }

    // MARK: - 5. 搜索转化 1.0 / 0.5

    func testSearchConvertedWhenPlayedMatchingTrack() {
        let played = makeTrack("p1", title: "晴天", artists: ["周杰伦"])
        let signals = makeSignals(
            searches: [
                DatedKeyword(keyword: "晴天", at: now),
                DatedKeyword(keyword: "不存在的词", at: now),
            ],
            plays: [play(played, at: now)]
        )
        let profile = HeartbeatProfileRules.buildProfile(signals)
        let searchMass = mass(channelWeight: HeartbeatPolicies.wSearch, distinct: 2,
                              knee: HeartbeatPolicies.kneeSearch)
        // "晴天" 命中已播放歌曲 → 质量 1.0；"不存在的词" 未转化 → 0.5；总权 1.5
        XCTAssertEqual(profile.searchHints.count, 2)
        XCTAssertEqual(profile.searchHints[0].keyword, "晴天")
        XCTAssertEqual(profile.searchHints[0].weight, searchMass * 1.0 / 1.5, accuracy: 1e-12)
        XCTAssertEqual(profile.searchHints[1].keyword, "不存在的词")
        XCTAssertEqual(profile.searchHints[1].weight, searchMass * 0.5 / 1.5, accuracy: 1e-12)

        // 歌手命中同样算转化（关键词 "周杰伦" 命中播放曲的歌手）
        let hit = HeartbeatProfileRules.buildProfile(makeSignals(
            searches: [DatedKeyword(keyword: "周杰伦", at: now)],
            plays: [play(played, at: now)]
        ))
        let singleMass = mass(channelWeight: HeartbeatPolicies.wSearch, distinct: 1,
                              knee: HeartbeatPolicies.kneeSearch)
        XCTAssertEqual(hit.searchHints[0].weight, singleMass * 1.0, accuracy: 1e-12)

        // 未命中 vs 命中：同批两条搜索，命中歌名的权重是未命中歌手的 2 倍（1.0 : 0.5）
        let miss = HeartbeatProfileRules.buildProfile(makeSignals(
            searches: [
                DatedKeyword(keyword: "周杰伦", at: now),
                DatedKeyword(keyword: "晴天", at: now),
            ],
            plays: [play(makeTrack("p2", title: "晴天", artists: ["陈奕迅"]), at: now)]
        ))
        let pairMass = mass(channelWeight: HeartbeatPolicies.wSearch, distinct: 2,
                            knee: HeartbeatPolicies.kneeSearch)
        XCTAssertEqual(miss.searchHints.count, 2)
        XCTAssertEqual(miss.searchHints[0].keyword, "周杰伦")
        XCTAssertEqual(miss.searchHints[0].weight, pairMass * 0.5 / 1.5, accuracy: 1e-12)
        XCTAssertEqual(miss.searchHints[1].keyword, "晴天")
        XCTAssertEqual(miss.searchHints[1].weight, pairMass * 1.0 / 1.5, accuracy: 1e-12)
        XCTAssertEqual(miss.searchHints[1].weight / miss.searchHints[0].weight, 2.0, accuracy: 1e-12)

        // 繁简/大小写命中已播放曲也算转化："周杰倫" 命中 "周杰伦"
        let folded = HeartbeatProfileRules.buildProfile(makeSignals(
            searches: [DatedKeyword(keyword: "周杰倫", at: now)],
            plays: [play(played, at: now)]
        ))
        XCTAssertEqual(folded.searchHints[0].keyword, "周杰倫")
        XCTAssertEqual(folded.searchHints[0].weight, singleMass * 1.0, accuracy: 1e-12)

        // 空词不计入转化/总数/提示
        let withBlank = HeartbeatProfileRules.buildProfile(makeSignals(
            searches: [
                DatedKeyword(keyword: "", at: now),
                DatedKeyword(keyword: "   ", at: now),
                DatedKeyword(keyword: "晴天", at: now),
            ],
            plays: [play(played, at: now)]
        ))
        XCTAssertEqual(withBlank.searchHints.count, 1)
        XCTAssertEqual(withBlank.searchHints[0].keyword, "晴天")
        XCTAssertEqual(withBlank.searchHints[0].weight, singleMass, accuracy: 1e-12)
    }

    func testEmptySearchKeywordsAreIgnored() {
        let onlyBlank = HeartbeatProfileRules.buildProfile(makeSignals(searches: [
            DatedKeyword(keyword: "", at: now),
            DatedKeyword(keyword: "  \n ", at: now),
        ]))
        XCTAssertTrue(onlyBlank.searchHints.isEmpty)
        XCTAssertTrue(onlyBlank.vec.isEmpty)
        XCTAssertTrue(onlyBlank.artist.isEmpty)
        XCTAssertTrue(onlyBlank.isEmpty)

        // 同词异体（简/繁）dedupe 成一个 distinct；artist key 用折叠后的词
        let folded = HeartbeatProfileRules.buildProfile(makeSignals(searches: [
            DatedKeyword(keyword: "周杰伦", at: now),
            DatedKeyword(keyword: "周杰倫", at: now),
        ]))
        let singleMass = mass(channelWeight: HeartbeatPolicies.wSearch, distinct: 1,
                              knee: HeartbeatPolicies.kneeSearch)
        XCTAssertEqual(folded.searchHints.count, 2)
        XCTAssertEqual(folded.searchHints.map(\.keyword), ["周杰伦", "周杰倫"])
        XCTAssertEqual(folded.searchHints[0].weight, singleMass / 2, accuracy: 1e-12)
        XCTAssertEqual(folded.searchHints[1].weight, singleMass / 2, accuracy: 1e-12)
        // 两种写法都归并到同一个折叠后的歌手键（单歌手归一化 → 1.0）
        XCTAssertEqual(folded.artist.keys.sorted(), ["周杰伦"])
        XCTAssertEqual(folded.artist["周杰伦"]!, 1.0, accuracy: 1e-12)

        // 带空白的关键词：hint 存 trim 后的原始词；artist 用折叠后的键（简繁归一到「周杰伦」）
        let spaced = HeartbeatProfileRules.buildProfile(makeSignals(searches: [
            DatedKeyword(keyword: "  周杰倫  ", at: now),
        ]))
        XCTAssertEqual(spaced.searchHints.map(\.keyword), ["周杰倫"])
        XCTAssertEqual(spaced.artist.keys.sorted(), ["周杰伦"])
        XCTAssertEqual(spaced.artist["周杰伦"]!, 1.0, accuracy: 1e-12)
    }

    // MARK: - 6. 搜索词命中（TextFold / 非第二套身份）

    func testSearchKeywordMatchUsesIdentityPrimitives() {
        let jay = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let duet = makeTrack("t2", title: "千里之外", artists: ["周杰伦", "费玉清"])
        let english = makeTrack("t3", title: "Love Story", artists: ["Taylor Swift"])
        let traditional = makeTrack("t4", title: "愛人", artists: ["周杰倫"])

        // 歌名包含（关键词命中，不是同曲身份）
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("晴天", jay))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("  晴天  ", jay))
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("雨天", jay))
        // 含版本后缀/更长歌名也算命中：只做关键词包含，不做版本/身份判定
        let live = makeTrack("t5", title: "晴天 (Live)", artists: ["周杰伦"])
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("晴天", live))
        let other = makeTrack("t6", title: "晴天娃娃", artists: ["周杰伦"])
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("晴天", other))
        // 关键词比歌名长时，歌名不反向包含
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("晴天娃娃", jay))

        // 歌手命中
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("周杰伦", jay))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("周杰伦", duet))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("费玉清", duet))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("费玉", duet))
        // 歌手与关键词互相包含
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("周杰伦费玉清", duet))
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("林俊杰Jay", jay))
        let jj = makeTrack("t7", title: "江南", artists: ["林俊杰"])
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("林俊杰Jay", jj))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("林俊", jj))

        // 大小写 / 全角 / 繁简
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("love", english))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("LOVE STORY", english))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("Ｌｏｖｅ", english))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("taylor", english))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("周杰伦", traditional))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("周杰倫", jay))
        XCTAssertTrue(HeartbeatProfileRules.searchKeywordMatches("爱人", traditional))
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("愛", jay))

        // 空词/纯空白不命中
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("", jay))
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("   ", jay))

        // 正常关键词不误伤
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("林俊杰", jay))
        XCTAssertFalse(HeartbeatProfileRules.searchKeywordMatches("love", jay))
    }

    func testBestSearchHintSelection() {
        let track = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        let hints = [
            HeartbeatSearchHint(keyword: "晴天", weight: 0.10),
            HeartbeatSearchHint(keyword: "周杰伦", weight: 0.30),
            HeartbeatSearchHint(keyword: "雨天", weight: 0.90),
        ]
        XCTAssertEqual(HeartbeatProfileRules.bestSearchHint(track, hints: hints),
                       HeartbeatSearchHint(keyword: "周杰伦", weight: 0.30))

        // 同权重取先出现的（旧 `>` 口径）
        let tied = [
            HeartbeatSearchHint(keyword: "晴天", weight: 0.20),
            HeartbeatSearchHint(keyword: "周杰伦", weight: 0.20),
        ]
        XCTAssertEqual(HeartbeatProfileRules.bestSearchHint(track, hints: tied)?.keyword, "晴天")

        // 繁简/大小写匹配
        let folded = [HeartbeatSearchHint(keyword: "周杰倫", weight: 0.25)]
        XCTAssertEqual(HeartbeatProfileRules.bestSearchHint(track, hints: folded)?.keyword, "周杰倫")

        // 无命中 / 空 hints / 空词
        XCTAssertNil(HeartbeatProfileRules.bestSearchHint(track, hints: []))
        XCTAssertNil(HeartbeatProfileRules.bestSearchHint(track, hints: [
            HeartbeatSearchHint(keyword: "陈奕迅", weight: 0.9),
            HeartbeatSearchHint(keyword: "", weight: 0.5),
        ]))
        XCTAssertNil(HeartbeatProfileRules.bestSearchHint(track, hints: [
            HeartbeatSearchHint(keyword: "   ", weight: 0.5),
        ]))
    }

    // MARK: - 7. seen7d / lastPlayed / playCount

    func testSeen7dBuiltFromEvents() {
        let exactly7 = makeTrack("t7", title: "整七天", artists: ["甲"])
        let justOver = makeTrack("t7p", title: "七天一秒", artists: ["乙"])
        let eight = makeTrack("t8", title: "八天", artists: ["丙"])
        let fresh = makeTrack("t0", title: "刚刚", artists: ["丁"])
        let future = makeTrack("tf", title: "未来", artists: ["戊"])
        let threshold = HeartbeatPolicies.seen7dDays * HeartbeatPolicies.secondsPerDay
        XCTAssertEqual(threshold, 7 * 86_400, accuracy: 1e-9)

        let profile = HeartbeatProfileRules.buildProfile(makeSignals(plays: [
            play(fresh, at: now),
            play(exactly7, at: now.addingTimeInterval(-threshold)),
            play(justOver, at: now.addingTimeInterval(-threshold - 1)),
            play(eight, at: now.addingTimeInterval(-8 * day)),
            play(future, at: now.addingTimeInterval(day)),
        ]))
        XCTAssertTrue(profile.seen7d.contains(fresh.id))
        XCTAssertTrue(profile.seen7d.contains(exactly7.id))
        XCTAssertFalse(profile.seen7d.contains(justOver.id))
        XCTAssertFalse(profile.seen7d.contains(eight.id))
        XCTAssertTrue(profile.seen7d.contains(future.id))
        XCTAssertEqual(profile.seen7d.count, 3)

        XCTAssertEqual(profile.lastPlayed[fresh.id], now)
        XCTAssertEqual(profile.lastPlayed[exactly7.id], now.addingTimeInterval(-threshold))
        XCTAssertEqual(profile.lastPlayed[eight.id], now.addingTimeInterval(-8 * day))
        XCTAssertEqual(profile.lastPlayed[future.id], now.addingTimeInterval(day))
        XCTAssertEqual(profile.playCount[fresh.id], 1)
        XCTAssertEqual(profile.playCount.count, 5)

        // 同曲多条事件：lastPlayed 取最新 startedAt；playCount 累加；seen7d 看最近一条
        let repeated = makeTrack("r1", title: "重复", artists: ["甲"])
        let repeatedProfile = HeartbeatProfileRules.buildProfile(makeSignals(plays: [
            play(repeated, at: now.addingTimeInterval(-10 * day)),
            play(repeated, at: now.addingTimeInterval(-2 * day)),
        ]))
        XCTAssertEqual(repeatedProfile.lastPlayed[repeated.id], now.addingTimeInterval(-2 * day))
        XCTAssertEqual(repeatedProfile.playCount[repeated.id], 2)
        XCTAssertTrue(repeatedProfile.seen7d.contains(repeated.id))

        // 空事件：全空
        let empty = HeartbeatProfileRules.buildProfile(makeSignals())
        XCTAssertTrue(empty.seen7d.isEmpty)
        XCTAssertTrue(empty.lastPlayed.isEmpty)
        XCTAssertTrue(empty.playCount.isEmpty)
        XCTAssertTrue(empty.isEmpty)
    }

    // MARK: - 8. primarySinger / languageTag / tags / features / cosine

    func testFeaturesTagsLanguageAndPrimarySinger() {
        // primarySinger：artists.first trim + 简繁折叠；空则首个非空
        XCTAssertEqual(HeartbeatProfileRules.primarySinger(
            makeTrack("t", title: "歌", artists: ["周杰伦"])), "周杰伦")
        XCTAssertEqual(HeartbeatProfileRules.primarySinger(
            makeTrack("t", title: "歌", artists: [" 周杰倫 "])), "周杰伦")
        XCTAssertEqual(HeartbeatProfileRules.primarySinger(
            makeTrack("t", title: "歌", artists: ["周杰伦", "费玉清"])), "周杰伦")
        XCTAssertEqual(HeartbeatProfileRules.primarySinger(
            makeTrack("t", title: "歌", artists: ["", "  ", "林俊杰", "周杰伦"])), "林俊杰")
        XCTAssertEqual(HeartbeatProfileRules.primarySinger(
            makeTrack("t", title: "歌", artists: ["   "])), "")
        XCTAssertEqual(HeartbeatProfileRules.primarySinger(
            makeTrack("t", title: "歌", artists: [])), "")

        // languageTag
        XCTAssertEqual(HeartbeatProfileRules.languageTag(
            makeTrack("t", title: "歌", artists: ["Adele"])), "欧美")
        XCTAssertEqual(HeartbeatProfileRules.languageTag(
            makeTrack("t", title: "歌", artists: ["Taylor Swift"])), "欧美")
        XCTAssertEqual(HeartbeatProfileRules.languageTag(
            makeTrack("t", title: "歌", artists: ["Édith Piaf"])), "欧美")
        XCTAssertEqual(HeartbeatProfileRules.languageTag(
            makeTrack("t", title: "歌", artists: ["周杰伦"])), "华语")
        XCTAssertEqual(HeartbeatProfileRules.languageTag(
            makeTrack("t", title: "歌", artists: ["Adele", "周杰伦"])), "华语")
        XCTAssertEqual(HeartbeatProfileRules.languageTag(
            makeTrack("t", title: "歌", artists: [])), "华语")

        // tags：风格表优先，未知歌手回退 [languageTag]
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: ["周杰伦"])), ["华语流行", "R&B", "中国风"])
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: ["陈奕迅"])), ["华语流行", "粤语流行", "情歌"])
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: ["Adele"])), ["欧美流行", "灵魂乐"])
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: ["测试歌手"])), ["华语"])
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: ["Some Artist"])), ["欧美"])
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: [])), ["华语"])
        // 简繁折叠后查表
        XCTAssertEqual(HeartbeatProfileRules.tags(
            makeTrack("t", title: "歌", artists: ["周杰倫"])), ["华语流行", "R&B", "中国风"])
        // 风格表完整（旧版 45 位；防止漏抄/改表）
        XCTAssertEqual(HeartbeatProfileRules.styleTags.count, 45)
        XCTAssertEqual(HeartbeatProfileRules.styleTags["周杰伦"], ["华语流行", "R&B", "中国风"])
        XCTAssertEqual(HeartbeatProfileRules.styleTags["陈奕迅"], ["华语流行", "粤语流行", "情歌"])
        XCTAssertEqual(HeartbeatProfileRules.styleTags["Adele"], ["欧美流行", "灵魂乐"])
        XCTAssertEqual(HeartbeatProfileRules.styleTags["那英"], ["华语流行", "影视OST"])
        XCTAssertEqual(HeartbeatProfileRules.styleTags["Imagine Dragons"], ["摇滚", "欧美"])
        XCTAssertEqual(HeartbeatProfileRules.styleTags["Linkin Park"], ["摇滚", "欧美"])

        // features：singer=2.0, lang=1.0, tag=1.5, 相邻 bigram +1.0
        let jay = makeTrack("t", title: "晴天", artists: ["周杰伦"])
        XCTAssertEqual(HeartbeatProfileRules.features(jay), [
            "singer:周杰伦": 2.0,
            "lang:华语": 1.0,
            "tag:华语流行": 1.5,
            "tag:R&B": 1.5,
            "tag:中国风": 1.5,
            "ng:晴天": 1.0,
        ])
        let unknown = makeTrack("t", title: "abc", artists: ["测试歌手"])
        XCTAssertEqual(HeartbeatProfileRules.features(unknown), [
            "singer:测试歌手": 2.0,
            "lang:华语": 1.0,
            "tag:华语": 1.5,
            "ng:ab": 1.0,
            "ng:bc": 1.0,
        ])
        // 相邻 bigram 重复计数累加
        let repeated = makeTrack("t", title: "aaaa", artists: ["测试歌手"])
        XCTAssertEqual(HeartbeatProfileRules.features(repeated)["ng:aa"]!, 3.0)
        // 单字/空歌名无 bigram；首尾空白去掉；中间空格保留为字符
        let single = makeTrack("t", title: " A ", artists: ["测试歌手"])
        XCTAssertNil(HeartbeatProfileRules.features(single)["ng:A "])
        XCTAssertEqual(HeartbeatProfileRules.features(single)["singer:测试歌手"]!, 2.0)
        let spaced = makeTrack("t", title: "a b", artists: ["测试歌手"])
        XCTAssertEqual(HeartbeatProfileRules.features(spaced)["ng:a "]!, 1.0)
        XCTAssertEqual(HeartbeatProfileRules.features(spaced)["ng: b"]!, 1.0)
        // 空歌手：无 singer 键
        let noArtist = makeTrack("t", title: "无歌手", artists: [])
        let noArtistFeatures = HeartbeatProfileRules.features(noArtist)
        XCTAssertNil(noArtistFeatures["singer:"])
        XCTAssertEqual(noArtistFeatures["lang:华语"]!, 1.0)
        XCTAssertEqual(noArtistFeatures["tag:华语"]!, 1.5)
        // 英文歌手走欧美风格表
        let adele = makeTrack("t", title: "Hello", artists: ["Adele"])
        XCTAssertEqual(HeartbeatProfileRules.features(adele), [
            "singer:Adele": 2.0,
            "lang:欧美": 1.0,
            "tag:欧美流行": 1.5,
            "tag:灵魂乐": 1.5,
            "ng:He": 1.0,
            "ng:el": 1.0,
            "ng:ll": 1.0,
            "ng:lo": 1.0,
        ])

        // cosine：稀疏余弦，min(1.0, ...)
        XCTAssertEqual(HeartbeatProfileRules.cosine(["a": 1, "b": 1], ["a": 1, "b": 1]), 1.0,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine(["a": 1, "b": 1], ["a": 1]),
                       1.0 / sqrt(2.0), accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine(["a": 2], ["a": 1]), 1.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine(["a": 1], ["b": 1]), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine([:], ["a": 1]), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine(["a": 1], [:]), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine([:], [:]), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.cosine(["a": 0], ["a": 1]), 0.0, accuracy: 1e-12)
        let seed = makeTrack("s", title: "晴天", artists: ["周杰伦"])
        let same = HeartbeatProfileRules.cosine(
            HeartbeatProfileRules.features(seed), HeartbeatProfileRules.features(seed))
        XCTAssertEqual(same, 1.0, accuracy: 1e-12)
        let other = makeTrack("o", title: "十年", artists: ["陈奕迅"])
        let cross = HeartbeatProfileRules.cosine(
            HeartbeatProfileRules.features(seed), HeartbeatProfileRules.features(other))
        XCTAssertGreaterThan(cross, 0)
        XCTAssertLessThan(cross, 1)
        XCTAssertEqual(cross, HeartbeatProfileRules.cosine(
            HeartbeatProfileRules.features(other), HeartbeatProfileRules.features(seed)),
                       accuracy: 1e-12)
    }

    // MARK: - 9. 归一化 / top 列表 / 排序确定性

    func testArtistAndTagNormalizationAndTopLists() {
        // 权重不同：周杰伦 3 首、陈奕迅 2 首、Adele 1 首（全是各自不同曲目）
        let downloads = [
            DatedTrack(track: makeTrack("j1", title: "晴天", artists: ["周杰伦"]), at: now),
            DatedTrack(track: makeTrack("j2", title: "稻香", artists: ["周杰伦"]), at: now),
            DatedTrack(track: makeTrack("j3", title: "七里香", artists: ["周杰伦"]), at: now),
            DatedTrack(track: makeTrack("e1", title: "十年", artists: ["陈奕迅"]), at: now),
            DatedTrack(track: makeTrack("e2", title: "浮夸", artists: ["陈奕迅"]), at: now),
            DatedTrack(track: makeTrack("a1", title: "Hello", artists: ["Adele"]), at: now),
        ]
        let profile = HeartbeatProfileRules.buildProfile(makeSignals(downloads: downloads))

        // 歌手归一化：3/6 → 1.0，2/6 → 2/3，1/6 → 1/3
        XCTAssertEqual(profile.artist["周杰伦"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(profile.artist["陈奕迅"]!, 2.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(profile.artist["Adele"]!, 1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(profile.artist.values.max()!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(profile.topArtists, ["周杰伦", "陈奕迅", "Adele"])

        // 标签归一化：华语流行 5/6 → 1.0；R&B/中国风 3/6 → 0.6；粤语流行/情歌 2/6 → 0.4；欧美流行/灵魂乐 1/6 → 0.2
        XCTAssertEqual(profile.tag["华语流行"]!, 1.0, accuracy: 1e-12)
        XCTAssertEqual(profile.tag["R&B"]!, 0.6, accuracy: 1e-12)
        XCTAssertEqual(profile.tag["中国风"]!, 0.6, accuracy: 1e-12)
        XCTAssertEqual(profile.tag["粤语流行"]!, 0.4, accuracy: 1e-12)
        XCTAssertEqual(profile.tag["情歌"]!, 0.4, accuracy: 1e-12)
        XCTAssertEqual(profile.tag["欧美流行"]!, 0.2, accuracy: 1e-12)
        XCTAssertEqual(profile.tag["灵魂乐"]!, 0.2, accuracy: 1e-12)
        XCTAssertEqual(profile.tag.values.max()!, 1.0, accuracy: 1e-12)
        // topTags 前 3：华语流行；R&B 与 中国风同分按键升序（"R&B" < "中国风"）
        XCTAssertEqual(profile.topTags, ["华语流行", "R&B", "中国风"])
        XCTAssertEqual(profile.topTags.count, HeartbeatPolicies.topTagLimit)

        // topArtists 上限 4 + 同分按键升序
        let names = ["A", "B", "C", "D", "E"]
        let five = (0..<5).map { index -> DatedTrack in
            DatedTrack(track: makeTrack("t\(index)", title: "歌\(index)", artists: [names[index]]), at: now)
        }
        let flat = HeartbeatProfileRules.buildProfile(makeSignals(downloads: five))
        XCTAssertEqual(flat.topArtists, ["A", "B", "C", "D"])
        XCTAssertEqual(flat.topArtists.count, HeartbeatPolicies.topArtistLimit)
        XCTAssertEqual(flat.artist["E"]!, 1.0, accuracy: 1e-12)

        // 单歌手：artist/tag 归一化到 1.0；topTags 是全部风格标签（按键升序）
        let single = HeartbeatProfileRules.buildProfile(makeSignals(
            downloads: [DatedTrack(track: makeTrack("j1", title: "晴天", artists: ["周杰伦"]), at: now)]
        ))
        XCTAssertEqual(Set(single.topTags), ["华语流行", "R&B", "中国风"])
        XCTAssertEqual(single.topTags, ["R&B", "中国风", "华语流行"])
    }

    // MARK: - 10. stalenessBonus / isPlayableCandidate

    func testStalenessBonusAndPlayableCandidate() {
        XCTAssertEqual(HeartbeatPolicies.oldChannelFreshnessHours, 48.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.stalenessMaxBonus, 18.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.stalenessPerDay, 0.6, accuracy: 1e-12)

        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: nil, now: now), 18.0,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: now, now: now), 0.0,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: at(10), now: now), 6.0,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: at(20), now: now), 12.0,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: at(29), now: now), 17.4,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: at(30), now: now), 18.0,
                       accuracy: 1e-12)
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: at(100), now: now), 18.0,
                       accuracy: 1e-12)
        // 未来时间按 0 天 → 0 分
        XCTAssertEqual(HeartbeatProfileRules.stalenessBonus(lastPlayed: now.addingTimeInterval(5 * day),
                                                            now: now), 0.0, accuracy: 1e-12)

        // isPlayableCandidate：歌名/歌手非空 + 45 <= duration <= 1200
        let valid = makeTrack("t", title: "晴天", artists: ["周杰伦"], duration: 200)
        XCTAssertTrue(HeartbeatProfileRules.isPlayableCandidate(valid))
        XCTAssertTrue(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "A", artists: ["B"], duration: 45)))
        XCTAssertTrue(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "A", artists: ["B"], duration: 1200)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "A", artists: ["B"], duration: 44.9)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "A", artists: ["B"], duration: 1200.1)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "A", artists: ["B"], duration: 0)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "A", artists: ["B"], duration: -10)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "", artists: ["周杰伦"], duration: 200)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "   ", artists: ["周杰伦"], duration: 200)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "晴天", artists: [], duration: 200)))
        XCTAssertFalse(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "晴天", artists: ["  "], duration: 200)))
        // 首个歌手为空时回退到首个非空
        XCTAssertTrue(HeartbeatProfileRules.isPlayableCandidate(
            makeTrack("t", title: "晴天", artists: ["", "周杰伦"], duration: 200)))

        XCTAssertEqual(HeartbeatPolicies.candidateMinSeconds, 45.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatPolicies.candidateMaxSeconds, 1200.0, accuracy: 1e-12)
    }
}
