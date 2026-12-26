import XCTest
import Foundation
import JZCore
@testable import JZDomain

// MARK: - 测试假件（B 线新增文件自带，不改共享 fakes）

actor BiliWiringSeedProvider: TrackSeedProviding {
    private var results: [String: Result<TrackSeed, AppFailure>] = [:]
    private let defaultResult: @Sendable (DisplayedTrack) -> Result<TrackSeed, AppFailure>
    private let delay: Duration
    private(set) var requested: [DisplayedTrack] = []

    init(delay: Duration = .zero,
         defaultResult: @escaping @Sendable (DisplayedTrack) -> Result<TrackSeed, AppFailure> = {
             .success(TrackSeed(display: $0))
         }) {
        self.delay = delay
        self.defaultResult = defaultResult
    }

    func set(_ result: Result<TrackSeed, AppFailure>, for id: TrackID) {
        results[id.key] = result
    }

    func seed(for display: DisplayedTrack, before deadline: Deadline) async
        -> Result<TrackSeed, AppFailure> {
        requested.append(display)
        if delay > .zero {
            do {
                try await Task.sleep(for: delay)
            } catch {
                return .failure(.cancelled)
            }
        }
        if let result = results[display.id.key] { return result }
        return defaultResult(display)
    }
}

actor BiliRecordingStreams: StreamServing {
    private var result: StreamResolution
    private(set) var targets: [PlaybackTarget] = []
    private(set) var calls = 0

    init(result: StreamResolution) { self.result = result }
    func setResult(_ result: StreamResolution) { self.result = result }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
        targets.append(target)
        return result
    }
}

actor BiliCapturingSnapshots: PlaybackSnapshotStoring {
    private(set) var saved: [PlaybackSnapshot] = []
    private let initial: PlaybackSnapshot?

    init(initial: PlaybackSnapshot? = nil) { self.initial = initial }
    func load() async -> PlaybackSnapshot? { initial }
    func save(_ snapshot: PlaybackSnapshot) async { saved.append(snapshot) }
    func clear() async {}
}

/// 播放/下载接线补充（主 Agent 已覆盖基础 display/seed 分离、失败停当前首、下载 round-trip；
/// 本文件只补：整列队列（解析前）、预取、断点恢复、失败重试、离线不跳/连跳上限、NowPlaying 封面/快照、
/// StreamEngine 期望时长用 seed、普通下载记录回归）。
final class BiliPlaybackWiringTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("bili-wiring-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    private func biliRow(_ musicID: String, title: String, singer: String,
                         album: String = "B站专辑", cover: String? = "https://i0.hdslb.com/row.jpg",
                         rank: Int = 1) -> DisplayedTrack {
        BiliRowRules.track(from: BiliChartItem(musicID: musicID, title: title, singer: singer,
                                               album: album, heat: 100, rank: rank,
                                               coverURL: cover))
    }

    private func candidateSeed(_ row: DisplayedTrack, raw: String? = nil) -> TrackSeed {
        TrackSeed(platform: .qq, platformID: raw ?? "qq-\(row.id.raw)",
                  title: "候选题名-\(row.id.raw)", artists: ["候选歌手"],
                  album: "候选专辑", duration: 200,
                  coverURL: "https://cand.example/\(row.id.raw).jpg")
    }

    private func fixtureAudio(_ duration: TimeInterval = 200) -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://x.example/a.mp3")!, backend: "test",
                      facts: AudioFacts(container: .mp3, totalBytes: 8_000_000,
                                        measuredKbps: 320, measuredDuration: duration,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    private func makePlaybackEngine(audio: FakeAudio, streams: BiliRecordingStreams,
                                    seeds: BiliWiringSeedProvider,
                                    nowPlaying: FakeNowPlaying = FakeNowPlaying(),
                                    snapshots: BiliCapturingSnapshots = BiliCapturingSnapshots())
        -> PlaybackEngine {
        PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                       session: FakeSession(), snapshots: snapshots, settings: FakeSettings(),
                       diagnostics: FakeDiagnostics(), seeds: seeds)
    }

    private func waitFor(_ condition: @escaping @Sendable () async -> Bool,
                         timeoutMs: Int = 2_000) async {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    // MARK: - 队列 = 整列（解析完成前就已是整列）

    func testQueueWholeColumnBeforeResolution() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio()))
        let seeds = BiliWiringSeedProvider(delay: .milliseconds(250)) { display in
            .success(TrackSeed(display: display))
        }
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        let rows = [biliRow("MA1", title: "雨爱", singer: "杨丞琳"),
                    biliRow("MA2", title: "第二首", singer: "某歌手"),
                    biliRow("MA3", title: "第三首", singer: "某歌手")]

        let tapped = await starter.play(from: rows, tapped: rows[1].id, origin: .chart)
        XCTAssertTrue(tapped)
        // seed 还在延迟中：队列必须已经是整列、当前项=点中行（未解析行不丢）
        let during = await engine.snapshot()
        XCTAssertEqual(during.queue?.items, rows, "点行即整列入队（含未解析行）")
        XCTAssertEqual(during.queue?.count, 3)
        XCTAssertEqual(during.index, 1)
        XCTAssertEqual(during.currentItem, rows[1])
        XCTAssertEqual(during.phase, .resolving)

        await waitFor { await audio.loadedURLs.count == 1 }
        let targets = await streams.targets
        XCTAssertEqual(targets.first?.display, rows[1])
        XCTAssertEqual(targets.first?.seed, TrackSeed(display: rows[1]))

        // 播放全部 / 随机：同样整列、不丢歌
        await starter.playAll(rows, origin: .chart)
        let all = await engine.snapshot()
        XCTAssertEqual(all.queue?.items, rows)
        XCTAssertEqual(all.index, 0)
        await starter.shuffleAll(rows, origin: .chart)
        let shuffled = await engine.snapshot()
        XCTAssertEqual(shuffled.queue?.items.count, 3)
        XCTAssertEqual(Set(shuffled.queue?.items.map(\.id) ?? []), Set(rows.map(\.id)),
                       "随机整列不丢歌")
    }

    // MARK: - 预取下一首走同一个 seed

    func testPrefetchUsesSeedForNextRow() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio(200)))
        let seeds = BiliWiringSeedProvider { display in
            .success(TrackSeed(platform: .qq, platformID: "qq-\(display.id.raw)",
                               title: "候选-\(display.id.raw)", artists: ["候选歌手"],
                               album: "候选专辑", duration: 200, coverURL: nil))
        }
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        let row0 = biliRow("MA10", title: "第一首", singer: "歌手甲")
        let row1 = biliRow("MA11", title: "第二首", singer: "歌手乙")
        await starter.play(from: [row0, row1], tapped: row0.id, origin: .chart)
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        await audio.emit(.tick(position: 185, duration: 200)) // 剩余 15s → 预取窗口（最后 20s 内）
        await waitFor { await streams.targets.count == 2 }

        let targets = await streams.targets
        XCTAssertEqual(targets.count, 2)
        XCTAssertEqual(targets[1].display, row1, "预取 target.display = 下一首榜单行")
        XCTAssertEqual(targets[1].seed.platformID, "qq-MA11", "预取同样先经 seed 解析（候选身份）")
        XCTAssertEqual(targets[1].seed.title, "候选-MA11")
        let requested = await seeds.requested
        XCTAssertEqual(requested.map(\.id), [row0.id, row1.id])
    }

    // MARK: - 断点恢复：当前行是 B 站行，恢复后重新解析 seed

    func testRestoreBilibiliQueue() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio()))
        let seeds = BiliWiringSeedProvider { display in
            .success(TrackSeed(platform: .qq, platformID: "qq-\(display.id.raw)",
                               title: "候选-\(display.id.raw)", artists: ["候选歌手"],
                               album: "候选专辑", duration: 200, coverURL: nil))
        }
        let rows = [biliRow("MA20", title: "雨爱", singer: "杨丞琳"),
                    biliRow("MA21", title: "第二首", singer: "某歌手")]
        let snapshot = PlaybackSnapshot(items: rows, origin: .chart, index: 1, position: 30,
                                        duration: 200, mode: .repeatAll, savedAt: Date(),
                                        completedNaturally: false)
        let snapshots = BiliCapturingSnapshots(initial: snapshot)
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds,
                                        snapshots: snapshots)
        await engine.start()
        let paused = await engine.snapshot()
        XCTAssertEqual(paused.phase, .paused, "恢复为暂停态，先不取流")
        XCTAssertEqual(paused.currentItem, rows[1])
        XCTAssertEqual(paused.position, 30)
        await engine.send(.command(.play))
        await waitFor { await streams.targets.count == 1 }

        let targets = await streams.targets
        XCTAssertEqual(targets[0].display, rows[1], "恢复后当前行=榜单行")
        XCTAssertEqual(targets[0].seed.platformID, "qq-MA21")
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.currentItem, rows[1])
        XCTAssertEqual(state.position, 30)
        let requested = await seeds.requested
        XCTAssertEqual(requested.map(\.id), [rows[1].id])
    }

    // MARK: - 失败重试：失败不缓存，点播放重新解析

    func testSeedFailureRetryResolvesAgain() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio()))
        let seeds = BiliWiringSeedProvider()
        let row = biliRow("MA30", title: "搜不到的歌", singer: "某歌手")
        await seeds.set(.failure(.unknown(BiliSeedFailure.unresolved)), for: row.id)
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        await starter.play(from: [row], tapped: row.id, origin: .chart)
        await waitFor { await engine.snapshot().phase == .failed(.unknown(BiliSeedFailure.unresolved)) }
        let failed = await engine.snapshot()
        XCTAssertEqual(failed.index, 0)
        XCTAssertEqual(failed.currentItem, row)
        XCTAssertEqual(failed.queue?.items, [row], "解析失败行仍在队列")
        let streamCallsBefore = await streams.calls
        XCTAssertEqual(streamCallsBefore, 0, "seed 失败不进 stream")

        // 恢复可解析 → 用户点播放 = 重试当前曲（不换歌）；失败未缓存
        await seeds.set(.success(candidateSeed(row)), for: row.id)
        await engine.send(.command(.play))
        await waitFor { await audio.loadedURLs.count == 1 }
        let recovered = await engine.snapshot()
        XCTAssertEqual(recovered.index, 0)
        XCTAssertEqual(recovered.currentItem, row)
        XCTAssertEqual(recovered.phase, .loading)
        let targets = await streams.targets
        XCTAssertEqual(targets.count, 1)
        XCTAssertEqual(targets[0].display, row)
        XCTAssertEqual(targets[0].seed, candidateSeed(row))
    }

    // MARK: - 离线失败停当前首（不跳）；自动续播失败连跳上限

    func testOfflineSeedFailureDoesNotAutoSkip() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio()))
        let seeds = BiliWiringSeedProvider()
        let rows = (0..<4).map { biliRow("MA4\($0)", title: "歌\($0)", singer: "某歌手") }
        for row in rows { await seeds.set(.failure(.offline), for: row.id) }
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()
        let queue = QueueFactory.all(rows, origin: .chart)!
        await engine.send(.startQueue(queue, index: 0, intent: .autoNext))
        await waitFor { await engine.snapshot().phase == .failed(.offline) }
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0, "离线不自动跳歌（FR-SRC-008）")
        XCTAssertEqual(state.queue?.items, rows)
        let calls = await streams.calls
        XCTAssertEqual(calls, 0)
    }

    func testAutoNextSeedFailureStopsAtSkipLimit() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio()))
        let seeds = BiliWiringSeedProvider()
        let rows = (0..<6).map { biliRow("MA5\($0)", title: "歌\($0)", singer: "某歌手") }
        for row in rows { await seeds.set(.failure(.unknown(BiliSeedFailure.unresolved)), for: row.id) }
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()
        let queue = QueueFactory.all(rows, origin: .chart)!
        await engine.send(.startQueue(queue, index: 0, intent: .autoNext))
        await waitFor {
            let state = await engine.snapshot()
            return state.consecutiveNoSource >= PlaybackPolicies.autoSkipLimit
                && state.phase == .failed(.unknown(BiliSeedFailure.unresolved))
        }
        let state = await engine.snapshot()
        XCTAssertEqual(state.consecutiveNoSource, PlaybackPolicies.autoSkipLimit)
        XCTAssertEqual(state.queue?.items, rows, "连跳失败也不丢整列")
        let calls = await streams.calls
        XCTAssertEqual(calls, 0)
    }

    // MARK: - 展示身份：NowPlaying 封面/专辑 + 快照都取榜单行

    func testNowPlayingArtworkAndSnapshotUseRow() async {
        let audio = FakeAudio()
        let streams = BiliRecordingStreams(result: .resolved(fixtureAudio()))
        let nowPlaying = FakeNowPlaying()
        let snapshots = BiliCapturingSnapshots()
        let row = biliRow("MA60", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love",
                          cover: "https://i0.hdslb.com/row-rainie.jpg")
        let seed = TrackSeed(platform: .kuwo, platformID: "kw-9", title: "候选歌名",
                             artists: ["候选歌手"], album: "候选专辑", duration: 240,
                             coverURL: "https://cand.example/candidate.jpg")
        let seeds = BiliWiringSeedProvider()
        await seeds.set(.success(seed), for: row.id)
        let engine = makePlaybackEngine(audio: audio, streams: streams, seeds: seeds,
                                        nowPlaying: nowPlaying, snapshots: snapshots)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        await starter.play(from: [row], tapped: row.id, origin: .chart)
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }

        let item = await nowPlaying.updated.last
        XCTAssertEqual(item?.title, "雨爱", "锁屏标题=榜单行")
        XCTAssertEqual(item?.artist, "杨丞琳", "锁屏歌手=榜单行")
        XCTAssertEqual(item?.album, "Rainie & Love", "锁屏专辑=榜单行")
        XCTAssertEqual(item?.artworkURL, URL(string: "https://i0.hdslb.com/row-rainie.jpg"),
                       "锁屏封面=榜单行封面（不是候选封面）")
        XCTAssertNotEqual(item?.artworkURL, URL(string: "https://cand.example/candidate.jpg"))
        XCTAssertNotEqual(item?.title, seed.title)
        XCTAssertNotEqual(item?.artist, seed.artists.first)

        let saves = await snapshots.saved
        let latest = saves.last
        XCTAssertNotNil(latest)
        XCTAssertEqual(latest?.items, [row], "快照只存榜单行快照")
        XCTAssertEqual(latest?.origin, .chart)
    }

    // MARK: - StreamEngine 期望时长用 seed（display.duration=0 不使验真失效）

    private func makeStreamEngine(adapters: [any StreamAdapting],
                                  transport: FakeTransport,
                                  local: FakeLocal = FakeLocal(),
                                  network: FakeNetwork = FakeNetwork()) -> StreamEngine {
        StreamEngine(adapters: adapters, transport: transport, cache: FakeCache(),
                     network: network, local: local, rescue: nil,
                     diagnostics: FakeDiagnostics())
    }

    private func biliTarget(duration: TimeInterval) -> PlaybackTarget {
        let row = biliRow("MA70", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        let seed = TrackSeed(platform: .qq, platformID: "qq-1", title: "雨爱",
                             artists: ["杨丞琳"], album: "Rainie & Love",
                             duration: duration, coverURL: nil)
        return PlaybackTarget(display: row, seed: seed)
    }

    private func mp3Head() -> Data {
        Data([0xFF, 0xFB, 0x90, 0x00] + Array(repeating: UInt8(0), count: 28))
    }

    func testStreamEngineUsesSeedDurationForVerification() async throws {
        // ① display.duration=0、seed.duration=200；Content-Length 200_000 → kbps=8 < 32 → 拒绝
        let urlLow = "https://x.example/low.mp3"
        let lowTransport = FakeTransport()
        await lowTransport.set(urlLow, status: 206,
                               headers: ["Content-Length": "200000", "Content-Type": "audio/mpeg"],
                               body: mp3Head())
        let lowAdapter = FakeAdapter(platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: urlLow)!, backend: "fake")]
        }
        let lowResult = await makeStreamEngine(adapters: [lowAdapter], transport: lowTransport)
            .resolve(biliTarget(duration: 200), intent: .userTap, before: Deadline.after(.seconds(8)))
        XCTAssertEqual(lowResult, .failed(.noSource),
                       "display.duration=0 时若不用 seed.duration 验真，8kbps 伪源会被放行")

        // ② 同 8MB 响应（320kbps）→ 通过（改的是期望时长，不是乱拒）
        let urlOk = "https://x.example/ok.mp3"
        let okTransport = FakeTransport()
        await okTransport.set(urlOk, status: 206,
                              headers: ["Content-Length": "8000000", "Content-Type": "audio/mpeg"],
                              body: mp3Head())
        let okAdapter = FakeAdapter(platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: urlOk)!, backend: "fake")]
        }
        let okResult = await makeStreamEngine(adapters: [okAdapter], transport: okTransport)
            .resolve(biliTarget(duration: 200), intent: .userTap, before: Deadline.after(.seconds(8)))
        XCTAssertNotNil(okResult.audio)

        // ③ 占位提示音（181_521 B）：seed.duration=200 → 拒绝；seed.duration=0（无时长证据）→ 放行（旧行为，登记）
        let urlPlaceholder = "https://x.example/placeholder.mp3"
        let placeholderTransport = FakeTransport()
        await placeholderTransport.set(
            urlPlaceholder, status: 206,
            headers: ["Content-Length": "\(StreamPolicies.placeholderBytes)",
                      "Content-Type": "audio/mpeg"],
            body: mp3Head())
        let placeholderAdapter = FakeAdapter(platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: urlPlaceholder)!, backend: "fake")]
        }
        let rejected = await makeStreamEngine(adapters: [placeholderAdapter],
                                              transport: placeholderTransport)
            .resolve(biliTarget(duration: 200), intent: .userTap, before: Deadline.after(.seconds(8)))
        XCTAssertEqual(rejected, .failed(.noSource), "seed 时长参与占位音频闸")
        let noDuration = await makeStreamEngine(adapters: [placeholderAdapter],
                                                transport: placeholderTransport)
            .resolve(biliTarget(duration: 0), intent: .userTap, before: Deadline.after(.seconds(8)))
        XCTAssertNotNil(noDuration.audio, "无时长证据（seed=0）沿旧行为放行；不属 B 站行正常路径")
    }

    func testStreamEngineLocalFactsUseSeedDuration() async throws {
        let row = biliRow("MA71", title: "雨爱", singer: "杨丞琳")
        let file = scratch.appendingPathComponent("local.mp3")
        var data = mp3Head()
        data.append(Data(repeating: 0, count: 300_000))
        try data.write(to: file)
        let local = FakeLocal()
        await local.set(file, for: row.id)
        let targetWithDuration = PlaybackTarget(
            display: row,
            seed: TrackSeed(platform: .qq, platformID: "qq-1", title: "雨爱",
                            artists: ["杨丞琳"], album: "B站专辑", duration: 200,
                            coverURL: nil))
        let engine = makeStreamEngine(adapters: [], transport: FakeTransport(), local: local)
        let resolved = await engine.resolve(targetWithDuration, intent: .userTap,
                                            before: Deadline.after(.seconds(8)))
        let audio = try XCTUnwrap(resolved.audio)
        XCTAssertEqual(audio.origin, .localFile)
        XCTAssertEqual(audio.facts.measuredDuration, 200, "本地分支期望时长取 seed.duration（预估）")
        XCTAssertEqual(audio.facts.measuredKbps, 12, "300_000 B / 200 s ≈ 12 kbps")

        // 占位 seed（行身份，duration 0，如本地/缓存早退）：measuredDuration 仍 nil（不造时长）
        let noDurationTarget = PlaybackTarget(display: row, seed: TrackSeed(display: row))
        let second = await engine.resolve(noDurationTarget, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        let audio2 = try XCTUnwrap(second.audio)
        XCTAssertNil(audio2.facts.measuredDuration)
        XCTAssertEqual(audio2.facts.measuredKbps, 0)
    }

    // MARK: - 下载记录 codec：普通行回归（B 站行 round-trip 已由 DownloadEngineTests 覆盖）

    func testDownloadRecordCodecNormalRowRegression() {
        let track = Fixture.track("1", platform: .qq, duration: 200)
        let item = DownloadItem(track: track, requestedQuality: .standard, status: .completed,
                                progress: .zero, fileName: "x.mp3",
                                localPath: "Download/Music/x.mp3")
        let record = DownloadRecordCodec.makeRecord(from: item)
        XCTAssertEqual(record.song.platform, "qq", "普通行仍写平台原值")
        XCTAssertEqual(record.song.id, TrackID(platform: "qq", raw: "1"))
        XCTAssertEqual(record.song.platformID, "1")
        XCTAssertEqual(record.displayTrack, track)
        let roundTrip = DownloadRecordCodec.makeItem(from: record)
        XCTAssertEqual(roundTrip.track, track)
        XCTAssertEqual(roundTrip.id, item.id)
    }
}
