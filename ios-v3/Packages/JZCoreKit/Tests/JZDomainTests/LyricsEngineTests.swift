import XCTest
import JZCore
@testable import JZDomain

// MARK: - 假件

actor FakeLyricsAdapter: LyricsAdapting {
    nonisolated let source: LyricsSourceID
    nonisolated let role: LyricsSourceRole
    private let result: LyricsFetchResult
    private let delay: Duration?
    private(set) var calls = 0

    init(source: LyricsSourceID, role: LyricsSourceRole, result: LyricsFetchResult,
         delay: Duration? = nil) {
        self.source = source
        self.role = role
        self.result = result
        self.delay = delay
    }

    func candidates(for song: DisplayedTrack, before deadline: Deadline) async -> LyricsFetchResult {
        calls += 1
        if let delay {
            do {
                try await ContinuousClock().sleep(for: delay)
            } catch {
                return .unavailable(.cancelled)
            }
        }
        return result
    }
}

actor FakeLyricsCache: LyricsCachePort {
    private var entries: [String: LyricsCacheEntry] = [:]
    private var limitValue = LyricsPolicies.cacheDefaultLimit
    private(set) var storedCount = 0

    func seed(_ entry: LyricsCacheEntry, for track: TrackID) {
        entries[track.key] = entry
    }

    func entry(for track: TrackID) async -> LyricsCacheEntry? {
        entries[track.key]
    }

    func store(_ entry: LyricsCacheEntry, for track: TrackID) async {
        entries[track.key] = entry
        storedCount += 1
    }

    func count() async -> Int { entries.count }

    func clear() async { entries = [:] }

    func limit() async -> Int { limitValue }
}

final class FakeLyricsDiagnostics: DiagnosticsPort, @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

// MARK: - 样本

func lyricsSong(title: String = "晴天", artist: String = "周杰伦",
                duration: TimeInterval = 269, platform: MusicPlatform = .qq) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: "id-\(title)"),
                   title: title, artists: [artist], album: "叶惠美",
                   duration: duration, coverURL: nil, platform: platform)
}

func lyricsCandidate(lines count: Int, source: LyricsSourceID = .qq,
                     role: LyricsSourceRole = .official,
                     claimed: RecordingRef? = RecordingRef(title: "晴天", artists: ["周杰伦"],
                                                          album: "叶惠美", duration: 269),
                     wordLevel: Bool = false,
                     declaredDuration: TimeInterval? = nil) -> LyricsCandidate {
    let lines = (0 ..< count).map { index -> LyricLine in
        let start = index * 4_000
        let words = wordLevel
            ? [LyricWord(text: "词\(index)", startMs: start, durationMs: 3_000)]
            : []
        return LyricLine(startMs: start, text: "第\(index)行", words: words)
    }
    let document = LyricsDocument(lines: lines, source: source,
                                 alignment: nil, declaredDuration: declaredDuration)
    return LyricsCandidate(document: document, role: role, claimedIdentity: claimed)
}

// MARK: - 引擎

final class LyricsEngineTests: XCTestCase {
    func testLoadedDocumentIsReturnedAndCachedWithIdentity() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8)]))
        let cache = FakeLyricsCache()
        let engine = LyricsEngine(adapters: [adapter], cache: cache,
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)

        guard case .loaded(let document) = outcome else {
            return XCTFail("应有词，实际 \(outcome)")
        }
        XCTAssertEqual(document.lines.count, 8)
        let stored = await cache.storedCount
        XCTAssertEqual(stored, 1, "过闸的词必须写缓存")
        let entry = await cache.entry(for: lyricsSong().id)
        XCTAssertEqual(entry?.identity.title, "晴天", "缓存条目必须带身份")
    }

    // MARK: - T94 纯音乐空态

    func testInstrumentalTrackWithNoCandidatesReportsInstrumental() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official, result: .candidates([]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(title: "晴天（纯音乐）", duration: 200),
                                          audioDuration: 200)
        XCTAssertEqual(outcome, .empty(.instrumental))
    }

    func testInstrumentalTrackOverridesUnavailableSources() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official, result: .unavailable(.timeout))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(title: "Song (Instrumental)", duration: 200),
                                          audioDuration: 200)
        XCTAssertEqual(outcome, .empty(.instrumental),
                       "已声明纯音乐时，源不可用也不应显示「没找到 + 重试」")
    }

    func testInstrumentalNoticeLyricsBecomesInstrumentalEmpty() async {
        let noticeLines = [
            "溺火", "编曲：特污兔-Dirtyrabbit 2", "钢琴：特污兔-Dirtyrabbit 2",
            "混音/母带：特污兔-Dirtyrabbit 2", "封面设计：无敌小蜗", "纯音乐，请欣赏",
        ].enumerated().map { LyricLine(startMs: $0.offset * 10_000, text: $0.element) }
        let document = LyricsDocument(lines: noticeLines, source: .qq)
        let candidate = LyricsCandidate(document: document, role: .official)
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([candidate]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(title: "溺火", duration: 195),
                                          audioDuration: 195)
        XCTAssertEqual(outcome, .empty(.instrumental),
                       "「纯音乐，请欣赏」+ 制作名单不是可唱歌词，应按纯音乐显示")
    }

    func testNormalTrackWithNoCandidatesKeepsNoCandidate() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official, result: .candidates([]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(duration: 200), audioDuration: 200)
        XCTAssertEqual(outcome, .empty(.noCandidate), "普通歌没有词仍按原原因说明")
    }

    func testCacheHitSkipsEveryAdapter() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8)]))
        let cache = FakeLyricsCache()
        let song = lyricsSong()
        await cache.seed(LyricsCacheEntry(identity: song.recordingRef,
                                          document: lyricsCandidate(lines: 8).document,
                                          savedAt: Date()),
                         for: song.id)
        let engine = LyricsEngine(adapters: [adapter], cache: cache,
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: song, audioDuration: 269)

        XCTAssertNotNil(outcome.document)
        let calls = await adapter.calls
        XCTAssertEqual(calls, 0, "缓存命中时不许再打网络")
    }

    func testExpiredCacheIsIgnoredAndRefetched() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8)]))
        let cache = FakeLyricsCache()
        let song = lyricsSong()
        let old = Date().addingTimeInterval(-LyricsPolicies.cacheTTL - 60)
        await cache.seed(LyricsCacheEntry(identity: song.recordingRef,
                                          document: lyricsCandidate(lines: 8).document,
                                          savedAt: old),
                         for: song.id)
        let engine = LyricsEngine(adapters: [adapter], cache: cache,
                                  diagnostics: FakeLyricsDiagnostics())
        _ = await engine.lyrics(for: song, audioDuration: 269)

        let calls = await adapter.calls
        XCTAssertEqual(calls, 1, "超过 4h 的缓存必须重取")
    }

    func testCacheWithDifferentVersionIsRejected() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8)]))
        let cache = FakeLyricsCache()
        let song = lyricsSong()
        let live = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"], duration: 249)
        await cache.seed(LyricsCacheEntry(identity: live,
                                          document: lyricsCandidate(lines: 8).document,
                                          savedAt: Date()),
                         for: song.id)
        let engine = LyricsEngine(adapters: [adapter], cache: cache,
                                  diagnostics: FakeLyricsDiagnostics())
        _ = await engine.lyrics(for: song, audioDuration: 269)

        let calls = await adapter.calls
        XCTAssertEqual(calls, 1, "缓存里是 Live 的词，studio 歌不许复用")
    }

    func testConcurrentCallsShareOneNetworkRound() async {
        let adapter = FakeLyricsAdapter(source: .kugou, role: .nameSearch,
                                        result: .candidates([lyricsCandidate(lines: 8,
                                                                             source: .kugou,
                                                                             role: .nameSearch)]),
                                        delay: .milliseconds(200))
        let cache = FakeLyricsCache()
        let engine = LyricsEngine(adapters: [adapter], cache: cache,
                                  diagnostics: FakeLyricsDiagnostics())
        let song = lyricsSong()

        async let a = engine.lyrics(for: song, audioDuration: 269)
        async let b = engine.lyrics(for: song, audioDuration: 269)
        async let c = engine.lyrics(for: song, audioDuration: 269)
        let outcomes = await [a, b, c]

        XCTAssertTrue(outcomes.allSatisfy { $0.document != nil })
        let calls = await adapter.calls
        XCTAssertEqual(calls, 1, "同一首并发请求只许发一次")
    }

    func testTooFewLinesReturnsEmptyReason() async {
        let adapter = FakeLyricsAdapter(source: .lrclib, role: .community,
                                        result: .candidates([lyricsCandidate(lines: 2,
                                                                             source: .lrclib,
                                                                             role: .community)]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        XCTAssertEqual(outcome, .empty(.tooFewLines))
    }

    func testIdentityRejectedCandidateNeverBecomesLyrics() async {
        let cover = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"], duration: 249)
        let adapter = FakeLyricsAdapter(source: .kuwo, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 20,
                                                                             source: .kuwo,
                                                                             claimed: cover)]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        XCTAssertEqual(outcome, .empty(.rejectedByIdentity))
    }

    func testWordLevelBeatsLineLevel() async {
        let line = FakeLyricsAdapter(source: .qq, role: .official,
                                     result: .candidates([lyricsCandidate(lines: 30)]))
        let word = FakeLyricsAdapter(source: .kugou, role: .nameSearch,
                                     result: .candidates([lyricsCandidate(lines: 10,
                                                                          source: .kugou,
                                                                          role: .nameSearch,
                                                                          wordLevel: true)]))
        let engine = LyricsEngine(adapters: [line, word], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        XCTAssertEqual(outcome.document?.source, .kugou, "逐字词优先于行级官方词（D-02）")
        XCTAssertEqual(outcome.document?.hasWordLevel, true)
    }

    func testDurationMismatchRejectsLyricsInsteadOfStretching() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8,
                                                                             declaredDuration: 200)]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(duration: 269), audioDuration: 269)
        XCTAssertEqual(outcome, .empty(.rejectedByDuration),
                       "来源 200s、实测 269s = 不同版本，宁缺勿错，不再按比例拉伸")
        XCTAssertNil(outcome.document)
    }

    func testDurationWithinToleranceLoadsWithoutStretch() async {
        let sameSong = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 202)
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(
                                            lines: 8, claimed: sameSong,
                                            declaredDuration: 200)]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(duration: 202), audioDuration: 202)
        XCTAssertNotNil(outcome.document, "4s 容差内视为同一录音，照常显示")
        XCTAssertNil(outcome.document?.alignment, "同版本不拉伸")
    }

    func testNoStretchWithoutDeclaredDuration() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8)]))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(duration: 400), audioDuration: 400)
        XCTAssertNil(outcome.document?.alignment, "没有来源时长就不许换算（FR-LYR-010）")
    }

    func testEverySourceTimedOutReturnsFailure() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .unavailable(.timeout))
        let engine = LyricsEngine(adapters: [adapter], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        XCTAssertEqual(outcome, .failed(.timeout))
    }

    func testOfflineOutranksTimeoutInFailureClassification() async {
        let timeout = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .unavailable(.timeout))
        let offline = FakeLyricsAdapter(source: .kuwo, role: .official,
                                        result: .unavailable(.offline))
        let engine = LyricsEngine(adapters: [timeout, offline], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics())
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        XCTAssertEqual(outcome, .failed(.offline))
    }

    func testEmptyIsNotCached() async {
        let adapter = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([]))
        let cache = FakeLyricsCache()
        let engine = LyricsEngine(adapters: [adapter], cache: cache,
                                  diagnostics: FakeLyricsDiagnostics())
        _ = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        let stored = await cache.storedCount
        XCTAssertEqual(stored, 0, "没词不许写缓存")
    }

    func testHardDeadlineCutsHangingSource() async {
        let hanging = FakeLyricsAdapter(source: .qq, role: .official,
                                        result: .candidates([lyricsCandidate(lines: 8)]),
                                        delay: .seconds(30))
        let engine = LyricsEngine(adapters: [hanging], cache: FakeLyricsCache(),
                                  diagnostics: FakeLyricsDiagnostics(),
                                  budget: .milliseconds(300))
        let began = Date()
        let outcome = await engine.lyrics(for: lyricsSong(), audioDuration: 269)
        let elapsed = Date().timeIntervalSince(began)
        XCTAssertLessThan(elapsed, 2, "整轮硬截止必须切断挂住的源，实际 \(elapsed)s")
        XCTAssertEqual(outcome, .failed(.timeout), "整轮 8s 没结果 = 失败（可重试），不是「暂无歌词」")
    }
}
