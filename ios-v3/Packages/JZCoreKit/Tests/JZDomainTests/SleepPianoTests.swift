import XCTest
import JZCore
@testable import JZDomain

// MARK: - 假件（T80 钢琴：目录 / 取流 / 播放器 / 歌单取数）

actor FakePianoFetcher: SleepPianoPlaylistFetching {
    private var results: [Result<[Track], AppFailure>]
    private(set) var calls: [SleepPianoSource] = []

    init(results: [Result<[Track], AppFailure>]) {
        self.results = results
    }

    func fetch(_ source: SleepPianoSource) async -> Result<[Track], AppFailure> {
        calls.append(source)
        guard !results.isEmpty else { return .failure(.offline) }
        return results.removeFirst()
    }
}

actor FakePianoCatalogProvider: SleepPianoCatalogProviding {
    private var snapshot: SleepPianoSnapshot
    private let refreshResult: SleepPianoSnapshot?
    private(set) var loadCalls = 0
    private(set) var refreshCalls = 0

    init(snapshot: SleepPianoSnapshot, refreshResult: SleepPianoSnapshot? = nil) {
        self.snapshot = snapshot
        self.refreshResult = refreshResult
    }

    func load() async -> SleepPianoSnapshot {
        loadCalls += 1
        return snapshot
    }

    func refreshIfNeeded(now: Date) async -> SleepPianoSnapshot {
        refreshCalls += 1
        if let refreshResult {
            snapshot = refreshResult
            return refreshResult
        }
        return snapshot
    }
}

actor FakePianoStreams: StreamServing {
    struct Call: Equatable {
        let title: String
        let trackID: String
        let intent: UserIntentKind
    }

    private(set) var calls: [Call] = []
    private let failure: AppFailure?

    init(failure: AppFailure? = nil) {
        self.failure = failure
    }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls.append(Call(title: target.display.title, trackID: target.trackID.key, intent: intent))
        if let failure { return .failed(failure) }
        let facts = AudioFacts(container: .mp3, totalBytes: 1024, measuredKbps: 128,
                               measuredDuration: target.seed.duration, method: .localFile)
        let audio = ResolvedAudio(
            url: URL(fileURLWithPath: "/fake/piano/\(target.trackID.key).mp3"),
            backend: "fake-piano",
            facts: facts,
            identity: .same(.exactTitle),
            origin: .network,
            headers: ["Referer": "https://example.invalid"]
        )
        return .resolved(audio)
    }
}

actor FakePianoPlayer: SleepPianoPlayerPort {
    struct PlayCall: Equatable {
        let url: URL
        let headers: [String: String]
        let volume: Float
    }

    private(set) var plays: [PlayCall] = []
    private(set) var volumes: [Float] = []
    private(set) var pauseCount = 0
    private(set) var resumeCount = 0
    private(set) var stopCount = 0
    private let failure: AppFailure?
    private var continuation: AsyncStream<SleepPianoPlayerEvent>.Continuation?

    init(failure: AppFailure? = nil) {
        self.failure = failure
    }

    func events() async -> AsyncStream<SleepPianoPlayerEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func emit(_ event: SleepPianoPlayerEvent) {
        continuation?.yield(event)
    }

    func play(url: URL, headers: [String: String], volume: Float) async throws(AppFailure) {
        if let failure { throw failure }
        plays.append(PlayCall(url: url, headers: headers, volume: volume))
    }

    func setVolume(_ volume: Float) async { volumes.append(volume) }
    func pause() async { pauseCount += 1 }
    func resume() async throws(AppFailure) {
        if let failure { throw failure }
        resumeCount += 1
    }
    func stop() async { stopCount += 1 }
}

// MARK: - 测试装配

private func pianoTrack(_ id: String, title: String, duration: Double = 180,
                        platform: String = "netease") -> Track {
    Track(platform: platform, platformID: id, name: title, singer: "Artist \(id)",
          album: "Sleep Piano", duration: duration)
}

private final class PianoRig: @unchecked Sendable {
    let files: SleepMemoryFiles
    let diagnostics: FakeSleepDiagnostics
    let clock: TestSleepClock
    let mixer: FakeSleepMixer
    let assets: FakeSleepAssets
    let presets: FakeSleepPresets
    let scheduler: ManualSleepScheduler
    let arbiter: FakeSleepArbiter
    let nowPlaying: FakeSleepNowPlaying
    let catalog: FakePianoCatalogProvider
    let streams: FakePianoStreams
    let player: FakePianoPlayer
    let engine: SleepEngine

    init(tracks: [Track], refreshTracks: [Track]? = nil,
         streamFailure: AppFailure? = nil, playFailure: AppFailure? = nil,
         now: Date = TestSleepClock.baseNow) async {
        let clock = TestSleepClock(now)
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let mixer = FakeSleepMixer()
        let assets = FakeSleepAssets()
        let presets = FakeSleepPresets()
        let scheduler = ManualSleepScheduler(clock: clock)
        let arbiter = FakeSleepArbiter()
        let nowPlaying = FakeSleepNowPlaying()
        let cached = SleepPianoSnapshot(tracks: tracks, fetchedAt: now,
                                        sourceID: SleepPianoCatalog.fingerprint, sourceName: "精选")
        let refreshed = refreshTracks.map {
            SleepPianoSnapshot(tracks: $0, fetchedAt: now,
                               sourceID: SleepPianoCatalog.fingerprint, sourceName: "精选")
        }
        let catalog = FakePianoCatalogProvider(snapshot: cached, refreshResult: refreshed)
        let streams = FakePianoStreams(failure: streamFailure)
        let player = FakePianoPlayer(failure: playFailure)
        let engine = SleepEngine(
            mixer: mixer, assets: assets, presets: presets, scheduler: scheduler,
            arbiter: arbiter, nowPlaying: nowPlaying, diagnostics: diagnostics,
            clock: { clock.now() }, pianoCatalog: catalog, pianoStreams: streams,
            pianoPlayer: player)
        self.files = files
        self.diagnostics = diagnostics
        self.clock = clock
        self.mixer = mixer
        self.assets = assets
        self.presets = presets
        self.scheduler = scheduler
        self.arbiter = arbiter
        self.nowPlaying = nowPlaying
        self.catalog = catalog
        self.streams = streams
        self.player = player
        self.engine = engine
        await arbiter.registerYielder(.sleep) { [weak engine] in
            await engine?.yieldToMusic()
        }
    }

    func start() async { await engine.start() }
    func snapshot() async -> SleepSnapshot { await engine.snapshot() }
    func advance(_ interval: TimeInterval) async { await scheduler.advance(by: interval) }

    func waitUntil(timeoutMs: Int = 2_000,
                   _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return true }
            do {
                try await Task.sleep(for: .milliseconds(2))
            } catch {
                return false
            }
        }
        return await condition()
    }

    func settle() async {
        do {
            try await Task.sleep(for: .milliseconds(80))
        } catch {
            return
        }
    }
}

// MARK: - 歌单快照仓库（TTL / 缓存回退 / 冷却）

final class SleepPianoCatalogStoreTests: XCTestCase {
    private let baseNow = Date(timeIntervalSince1970: 1_800_000_000)
    private var sourceCount: Int { SleepPianoCatalog.sources.count }
    private var fingerprint: String { SleepPianoCatalog.fingerprint }

    private func save(_ snapshot: SleepPianoSnapshot, to files: SleepMemoryFiles) async {
        do {
            try await JSONFileStore(files: files).save(snapshot, to: SleepPianoPolicies.storePath)
        } catch {
            XCTFail("预置快照失败: \(error)")
        }
    }

    private func failures(_ count: Int) -> [Result<[Track], AppFailure>] {
        Array(repeating: .failure(.offline), count: count)
    }

    func testCuratedCatalogHasThreeToFiveRecognizedPianoSources() {
        let sources = SleepPianoCatalog.sources
        XCTAssertTrue((3...5).contains(sources.count), "需求：3–5 个精选公开歌单源")
        XCTAssertEqual(Set(sources.map(\.id)).count, sources.count, "源 id 必须唯一")
        for source in sources {
            XCTAssertTrue(source.curated, "初始源必须人工精选（信任歌单主题）")
            guard let link = PlaylistLinkRules.detect(source.link) else {
                XCTFail("唯一歌单引擎识别不了链接：\(source.id) \(source.link)")
                continue
            }
            XCTAssertEqual(link.platform, source.platform, "\(source.id) 平台不一致")
            XCTAssertEqual(source.id, "\(source.platform.rawValue)-\(link.sourceID)",
                           "源 id 必须与唯一歌单引擎解析出的平台 + 歌单号一致")
        }
    }

    func testFreshSnapshotDoesNotFetch() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("1", title: "toki")],
                                        fetchedAt: baseNow.addingTimeInterval(-3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let fetcher = FakePianoFetcher(results: [.success([pianoTrack("2", title: "新曲")])])
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["1"])
        let calls = await fetcher.calls
        XCTAssertTrue(calls.isEmpty, "TTL 内且源配置未变不得联网")
    }

    func testExpiredSnapshotRefreshesFiltersAndPersists() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-25 * 3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let raw = [
            pianoTrack("new", title: "钢琴新曲"),
            pianoTrack("bad", title: "Live 现场"),
            pianoTrack("short", title: "太短", duration: 20),
            pianoTrack("new", title: "重复"),
        ]
        let fetcher = FakePianoFetcher(results: [.success(raw)] + failures(sourceCount - 1))
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["new"])
        XCTAssertEqual(got.fetchedAt, baseNow)
        XCTAssertEqual(got.sourceID, fingerprint, "快照记录完整源配置指纹（部分源失败也算本轮已刷新）")
        let firstCalls = await fetcher.calls
        XCTAssertEqual(firstCalls.count, sourceCount, "顺序取每源 1 次，不并发/不重试")
        XCTAssertEqual(firstCalls.map(\.id), SleepPianoCatalog.sources.map(\.id))
        XCTAssertEqual(firstCalls.first?.link, SleepPianoCatalog.sources[0].link)

        // 落盘可回读
        let reopened = SleepPianoCatalogStore(
            files: files, fetcher: FakePianoFetcher(results: [.failure(.offline)]))
        let loaded = await reopened.load()
        XCTAssertEqual(loaded.tracks.map(\.platformID), ["new"])

        // 新快照未过 TTL：再次 refresh 不联网
        let second = await store.refreshIfNeeded(now: baseNow.addingTimeInterval(60))
        XCTAssertEqual(second.tracks.map(\.platformID), ["new"])
        let secondCalls = await fetcher.calls
        XCTAssertEqual(secondCalls.count, sourceCount)
    }

    func testCatalogChangeInvalidatesFreshSnapshot() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-60),
                                        sourceID: "netease-12543759330", sourceName: "旧单源")
        await save(cached, to: files)
        let fetcher = FakePianoFetcher(
            results: [.success([pianoTrack("new", title: "钢琴新曲")])] + failures(sourceCount - 1))
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["new"], "源配置升级后即使未过 TTL 也要刷新")
        XCTAssertEqual(got.sourceID, fingerprint)
        let calls = await fetcher.calls
        XCTAssertEqual(calls.count, sourceCount)
    }

    func testFailureKeepsOldSnapshotAndCoolsDownBeforeRetry() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-25 * 3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let before = await files.raw(SleepPianoPolicies.storePath)
        let fetcher = FakePianoFetcher(results: failures(sourceCount * 2))
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["old"], "全部源失败保留旧快照")
        let after = await files.raw(SleepPianoPolicies.storePath)
        XCTAssertEqual(after, before, "失败不得覆盖/改写落盘快照")
        let calls1 = await fetcher.calls
        XCTAssertEqual(calls1.count, sourceCount, "每源 1 次后整体失败")

        // 冷却期内不自动重试
        _ = await store.refreshIfNeeded(now: baseNow.addingTimeInterval(60))
        let calls2 = await fetcher.calls
        XCTAssertEqual(calls2.count, sourceCount, "失败后冷却期不得自动重试")

        // 冷却结束后的下一次触发才重试
        _ = await store.refreshIfNeeded(now: baseNow.addingTimeInterval(60 * 60 + 1))
        let calls3 = await fetcher.calls
        XCTAssertEqual(calls3.count, sourceCount * 2)
    }

    func testFilteredEmptyKeepsOldSnapshot() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-25 * 3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let fetcher = FakePianoFetcher(
            results: Array(repeating: .success([pianoTrack("short", title: "短", duration: 5)]),
                           count: sourceCount))
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["old"], "过滤后为空必须回退旧快照")
        let calls = await fetcher.calls
        XCTAssertEqual(calls.count, sourceCount)
    }

    func testRateLimitedSourceStopsRemainingSources() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-25 * 3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let fetcher = FakePianoFetcher(
            results: [.failure(.unknown(ImportFailureCode.rateLimited))]
                + failures(sourceCount - 1))
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["old"])
        let calls1 = await fetcher.calls
        XCTAssertEqual(calls1.count, 1, "403/429 立即停后续源，不换方法重试")
        _ = await store.refreshIfNeeded(now: baseNow.addingTimeInterval(60))
        let calls2 = await fetcher.calls
        XCTAssertEqual(calls2.count, 1, "限流后冷却期内不自动重试")
    }

    func testBusyAbortsWithoutCooldown() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-25 * 3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let fetcher = FakePianoFetcher(
            results: [.failure(.unknown(ImportFailureCode.busy))] + failures(sourceCount))
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["old"])
        let calls1 = await fetcher.calls
        XCTAssertEqual(calls1.count, 1, "用户导入占用唯一引擎时立即中止本轮刷新")
        _ = await store.refreshIfNeeded(now: baseNow.addingTimeInterval(60))
        let calls2 = await fetcher.calls
        XCTAssertEqual(calls2.count, 1 + sourceCount, "busy 不进入冷却，下次触发仍可尝试")
    }

    func testPartialSourceFailureKeepsSuccessfulTracks() async {
        let files = SleepMemoryFiles()
        let cached = SleepPianoSnapshot(tracks: [pianoTrack("old", title: "旧曲")],
                                        fetchedAt: baseNow.addingTimeInterval(-25 * 3_600),
                                        sourceID: fingerprint, sourceName: "精选")
        await save(cached, to: files)
        let source1 = [
            pianoTrack("n1", title: "钢琴新曲 1", platform: "netease"),
            pianoTrack("n2", title: "钢琴新曲 2", platform: "netease"),
        ]
        let source3 = [pianoTrack("q1", title: "QQ 钢琴曲", platform: "qq")]
        var results: [Result<[Track], AppFailure>] = [.success(source1)]
        if sourceCount >= 2 { results.append(.failure(.offline)) }
        if sourceCount >= 3 { results.append(.success(source3)) }
        if sourceCount > 3 { results += failures(sourceCount - 3) }
        let fetcher = FakePianoFetcher(results: results)
        let store = SleepPianoCatalogStore(files: files, fetcher: fetcher)

        let got = await store.refreshIfNeeded(now: baseNow)
        XCTAssertEqual(got.tracks.map(\.platformID), ["n1", "q1", "n2"],
                       "部分源失败时保留成功源的交错合并结果")
        XCTAssertEqual(got.sourceID, fingerprint)
        XCTAssertEqual(got.fetchedAt, baseNow)
    }
}

// MARK: - 引擎钢琴层

final class SleepPianoEngineTests: XCTestCase {
    func testPianoStartsAndOnlyResolvesCurrentAndNext() async {
        let rig = await PianoRig(tracks: [pianoTrack("1", title: "T1"),
                                    pianoTrack("2", title: "T2"),
                                    pianoTrack("3", title: "T3")])
        await rig.start()
        await rig.engine.togglePiano()

        let snap = await rig.snapshot()
        XCTAssertEqual(snap.piano.phase, .playing)
        XCTAssertEqual(snap.piano.current?.title, "T1")
        XCTAssertEqual(snap.piano.next?.title, "T2")
        XCTAssertEqual(snap.piano.position, 1)
        XCTAssertEqual(snap.piano.total, 3)
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertTrue(snap.piano.hasPlaylist)

        let plays = await rig.player.plays
        XCTAssertEqual(plays.count, 1)
        XCTAssertEqual(plays[0].headers["Referer"], "https://example.invalid")

        let gotTwo = await rig.waitUntil { await rig.streams.calls.count == 2 }
        XCTAssertTrue(gotTwo, "起播后应预取下一首")
        await rig.settle()
        let calls = await rig.streams.calls
        XCTAssertEqual(calls.map(\.title), ["T1", "T2"], "只对当前+下一首发 resolve，不缓存整份歌单")
        XCTAssertEqual(calls.last?.intent, .autoNext)

        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
    }

    func testItemEndAdvancesAndLoopsAtEndWhileWhiteNoiseContinues() async {
        let rig = await PianoRig(tracks: [pianoTrack("1", title: "T1"),
                                    pianoTrack("2", title: "T2"),
                                    pianoTrack("3", title: "T3")])
        await rig.start()
        await rig.engine.toggleLayer("heavy-rain")
        await rig.engine.togglePiano()
        let started = await rig.waitUntil { await rig.snapshot().phase == .playing }
        XCTAssertTrue(started)

        await rig.player.emit(.itemEnded)
        let second = await rig.waitUntil {
            let snap = await rig.snapshot()
            let plays = await rig.player.plays
            return snap.piano.current?.title == "T2" && plays.count == 2
        }
        XCTAssertTrue(second, "播完自动下一首")
        await rig.player.emit(.itemEnded)
        let third = await rig.waitUntil {
            await rig.snapshot().piano.current?.title == "T3"
        }
        XCTAssertTrue(third)
        await rig.player.emit(.itemEnded)
        let looped = await rig.waitUntil {
            let snap = await rig.snapshot()
            return snap.piano.current?.title == "T1" && snap.piano.phase == .playing
        }
        XCTAssertTrue(looped, "列表循环：末尾播完回到第一首继续，不停止钢琴层")

        let snap = await rig.snapshot()
        XCTAssertEqual(snap.layers.map(\.id), ["heavy-rain"], "白噪音继续")
        XCTAssertEqual(snap.phase, .playing)
        let noisePlaying = await rig.mixer.isPlaying("heavy-rain")
        XCTAssertTrue(noisePlaying)
        let calls = await rig.streams.calls
        XCTAssertEqual(calls.map(\.title).prefix(4).map { $0 }, ["T1", "T2", "T3", "T1"],
                       "回绕后重新取第一首")
    }

    func testPianoAndNoiseShareVolumeFadeTimerAndRetainedResume() async {
        let rig = await PianoRig(tracks: [pianoTrack("1", title: "T1"), pianoTrack("2", title: "T2")])
        await rig.start()
        await rig.engine.toggleLayer("heavy-rain")
        await rig.engine.togglePiano()
        await rig.advance(0.8)
        let settled = await rig.waitUntil { await rig.snapshot().phase == .playing }
        XCTAssertTrue(settled)

        let both: Float = 0.7 / Float(2.0).squareRoot()
        let noiseVolume = await rig.mixer.volume(of: "heavy-rain")
        XCTAssertEqual(noiseVolume ?? 0, both, accuracy: 0.006, "两层等响度 trim 同时作用于白噪音")
        let playerVolume = await rig.player.volumes.last
        XCTAssertEqual(playerVolume ?? 0, both, accuracy: 0.006, "钢琴与白噪音同一套音量公式")

        await rig.engine.setPianoLevel(0.4)
        let pianoOnly: Float = 0.4 / Float(2.0).squareRoot()
        let changed = await rig.waitUntil {
            guard let last = await rig.player.volumes.last else { return false }
            return abs(last - pianoOnly) < 0.006
        }
        XCTAssertTrue(changed, "钢琴音量独立可调并立即下发")
        let noiseAfter = await rig.mixer.volume(of: "heavy-rain")
        XCTAssertEqual(noiseAfter ?? 0, both, accuracy: 0.006, "调钢琴音量不影响白噪音")

        await rig.engine.setTimer(minutes: 1)
        await rig.advance(60)
        await rig.advance(15)
        let fadingNoise = await rig.mixer.volume(of: "heavy-rain")
        let fadingPiano = await rig.player.volumes.last
        XCTAssertEqual(fadingNoise ?? 0, both * 0.5, accuracy: 0.02, "30s 淡出同时作用于白噪音")
        XCTAssertEqual(fadingPiano ?? 0, pianoOnly * 0.5, accuracy: 0.02, "30s 淡出同时作用于钢琴")

        await rig.advance(16)
        let retainedSnap = await rig.snapshot()
        XCTAssertEqual(retainedSnap.phase, .retainedAfterTimer)
        XCTAssertEqual(retainedSnap.piano.phase, .paused)
        let ownsAfterFade = await rig.arbiter.owner
        XCTAssertNil(ownsAfterFade, "定时停释放 owner")
        let stops = await rig.player.stopCount
        XCTAssertGreaterThanOrEqual(stops, 1, "定时停后钢琴播放器停止")

        // 定时停（retained）点一下钢琴 = 恢复保留混音（不是关掉）
        await rig.engine.togglePiano()
        let resumed = await rig.waitUntil {
            let snap = await rig.snapshot()
            let plays = await rig.player.plays
            return snap.phase == .playing && snap.piano.phase == .playing && plays.count == 2
        }
        XCTAssertTrue(resumed, "retained 态点钢琴恢复，而不是关层")
        let noiseResumed = await rig.mixer.isPlaying("heavy-rain")
        XCTAssertTrue(noiseResumed)
    }

    func testPauseResumeAndToggleOffFadesThenReleasesOwner() async {
        let rig = await PianoRig(tracks: [pianoTrack("1", title: "T1")])
        await rig.start()
        await rig.engine.togglePiano()
        await rig.advance(0.8)
        let playing = await rig.waitUntil { await rig.snapshot().phase == .playing }
        XCTAssertTrue(playing)

        await rig.engine.pause()
        let paused = await rig.snapshot()
        XCTAssertEqual(paused.phase, .paused)
        XCTAssertEqual(paused.piano.phase, .paused)
        let pauseCount = await rig.player.pauseCount
        XCTAssertEqual(pauseCount, 1)

        await rig.engine.play()
        let resumed = await rig.waitUntil {
            let snap = await rig.snapshot()
            return snap.phase == .playing && snap.piano.phase == .playing
        }
        XCTAssertTrue(resumed)
        let resumeCount = await rig.player.resumeCount
        XCTAssertEqual(resumeCount, 1)

        await rig.engine.togglePiano()
        let offSnap = await rig.snapshot()
        XCTAssertEqual(offSnap.piano.phase, .idle, "关层立即从 UI 消失（声音包络淡出）")
        await rig.advance(0.8)
        let idle = await rig.waitUntil { await rig.snapshot().phase == .idle }
        XCTAssertTrue(idle)
        let stopCount = await rig.player.stopCount
        XCTAssertGreaterThanOrEqual(stopCount, 1)
        let owner = await rig.arbiter.owner
        XCTAssertNil(owner, "无层后释放 owner")
    }

    func testPianoFailureShowsNoticeAndKeepsWhiteNoisePlaying() async {
        let rig = await PianoRig(tracks: [pianoTrack("1", title: "T1")], streamFailure: .offline)
        await rig.start()
        await rig.engine.toggleLayer("heavy-rain")
        await rig.engine.togglePiano()
        let settled = await rig.waitUntil { await rig.snapshot().notice != nil }
        XCTAssertTrue(settled)

        let snap = await rig.snapshot()
        XCTAssertEqual(snap.notice?.kind, .offline)
        XCTAssertEqual(snap.piano.phase, .idle)
        XCTAssertEqual(snap.layers.map(\.id), ["heavy-rain"])
        XCTAssertEqual(snap.phase, .playing)
        let noisePlaying = await rig.mixer.isPlaying("heavy-rain")
        XCTAssertTrue(noisePlaying, "钢琴失败不得拖垮白噪音")
        let plays = await rig.player.plays
        XCTAssertTrue(plays.isEmpty)
    }

    func testPrefetchPianoCategoryRefreshesCatalogWithoutPlaying() async {
        let refreshed = [pianoTrack("1", title: "T1"), pianoTrack("2", title: "T2")]
        let rig = await PianoRig(tracks: [], refreshTracks: refreshed)
        await rig.start()
        let before = await rig.snapshot()
        XCTAssertFalse(before.piano.hasPlaylist)

        await rig.engine.prefetch(category: .piano)
        let snap = await rig.snapshot()
        XCTAssertTrue(snap.piano.hasPlaylist)
        XCTAssertEqual(snap.piano.total, 2)
        XCTAssertEqual(snap.piano.phase, .idle)
        let refreshCalls = await rig.catalog.refreshCalls
        XCTAssertEqual(refreshCalls, 1)
        let mixerCalls = await rig.mixer.calls
        XCTAssertTrue(mixerCalls.isEmpty, "预热只刷歌单，不碰混音/播放")
        let acquire = await rig.arbiter.acquireCalls
        XCTAssertTrue(acquire.isEmpty, "预热不占 owner")
    }

    func testSkipManualAndModeSwitchKeepsCurrent() async {
        let rig = await PianoRig(tracks: [pianoTrack("1", title: "T1"),
                                    pianoTrack("2", title: "T2"),
                                    pianoTrack("3", title: "T3")])
        await rig.start()
        await rig.engine.togglePiano()
        let started = await rig.waitUntil { await rig.snapshot().piano.phase == .playing }
        XCTAssertTrue(started)

        await rig.engine.setPianoMode(.shuffle)
        let modeSnap = await rig.snapshot()
        XCTAssertEqual(modeSnap.piano.mode, .shuffle)
        XCTAssertEqual(modeSnap.piano.current?.title, "T1", "切模式当前曲保持")
        XCTAssertNotEqual(modeSnap.piano.next?.title, "T1", "随机不立即重复当前曲")

        await rig.engine.pianoSkip()
        let second = await rig.waitUntil {
            let snap = await rig.snapshot()
            let plays = await rig.player.plays
            return snap.piano.current?.title != "T1" && plays.count == 2
        }
        XCTAssertTrue(second, "手动下一首")
        await rig.engine.pianoSkip()
        let skipped2 = await rig.waitUntil {
            let snaps = await rig.snapshot()
            let plays = await rig.player.plays
            return snaps.piano.current != nil && plays.count == 3
        }
        XCTAssertTrue(skipped2)
        await rig.engine.pianoSkip()
        let looped = await rig.waitUntil {
            let snap = await rig.snapshot()
            return snap.piano.current != nil && snap.piano.phase == .playing
                && snap.piano.position == 1
        }
        XCTAssertTrue(looped, "手动跳到末尾后列表循环回到开头，不停止钢琴层")
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
    }

    func testNextBatchJumpsWithinPoolWithoutCatalogFetchAndKeepsNoise() async {
        let tracks = (1...61).map { pianoTrack("\($0)", title: "T\($0)") }
        let rig = await PianoRig(tracks: tracks)
        await rig.start()
        await rig.engine.toggleLayer("heavy-rain")
        await rig.engine.togglePiano()
        let started = await rig.waitUntil { await rig.snapshot().piano.phase == .playing }
        XCTAssertTrue(started)
        let prefetched = await rig.waitUntil { await rig.streams.calls.count == 2 }
        XCTAssertTrue(prefetched)
        let catalogCallsBefore = await rig.catalog.loadCalls
        let refreshCallsBefore = await rig.catalog.refreshCalls

        await rig.engine.pianoNextBatch()
        let moved = await rig.waitUntil {
            let snap = await rig.snapshot()
            let plays = await rig.player.plays
            return snap.piano.current?.title == "T61" && plays.count == 2
                && snap.piano.phase == .playing
        }
        XCTAssertTrue(moved, "换一批跳到下一批开头（61 首、批 60 → 第 61 首）")
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.piano.position, 61)
        XCTAssertEqual(snap.piano.total, 61)
        XCTAssertEqual(snap.piano.next?.title, "T1", "批末的下一首回到开头（列表循环）")
        XCTAssertEqual(snap.layers.map(\.id), ["heavy-rain"], "白噪音继续")
        let noisePlaying = await rig.mixer.isPlaying("heavy-rain")
        XCTAssertTrue(noisePlaying)
        let loadCallsAfter = await rig.catalog.loadCalls
        let refreshCallsAfter = await rig.catalog.refreshCalls
        XCTAssertEqual(loadCallsAfter, catalogCallsBefore + 1, "换一批只读本地快照")
        XCTAssertEqual(refreshCallsAfter, refreshCallsBefore, "换一批不联网刷新歌单")
        let prefetchedNext = await rig.waitUntil { await rig.streams.calls.count >= 4 }
        XCTAssertTrue(prefetchedNext, "换一批后只预取新的当前/下一首")
    }
}
