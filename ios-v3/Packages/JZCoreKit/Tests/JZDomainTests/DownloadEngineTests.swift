import XCTest
import JZCore
@testable import JZDomain

/// 读盘可被打断/放行的 FileStore：复现「start() 还在加载记录时并发 items()」。
private actor GatedDownloadStore: FileStore {
    private let inner = MemoryDownloadFileStore()
    private var readWaiter: CheckedContinuation<Void, Never>?
    private var holdRead = true

    func hasReadWaiter() -> Bool { readWaiter != nil }

    /// 预置记录（绕开 gated read，避免 save 的既有文件备份读被门住）。
    func seed(_ data: Data, at path: String) async throws(AppFailure) {
        try await inner.writeAtomically(data, to: path)
    }

    func releaseRead() {
        holdRead = false
        let pending = readWaiter
        readWaiter = nil
        pending?.resume()
    }

    func read(at path: String) async throws(AppFailure) -> Data {
        if holdRead {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                readWaiter = continuation
            }
        }
        return try await inner.read(at: path)
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        try await inner.writeAtomically(data, to: path)
    }

    func remove(at path: String) async throws(AppFailure) {
        try await inner.remove(at: path)
    }
}

private actor DownloadItemsProbe {
    private var result: [DownloadItem] = []
    private var done = false

    func set(_ items: [DownloadItem]) {
        result = items
        done = true
    }

    func isDone() -> Bool { done }
    func items() -> [DownloadItem] { result }
}

@MainActor
final class DownloadEngineTests: XCTestCase {
    private func makeEngine(stream: FakeQualityStream,
                            transport: FakeDownloadTransport = FakeDownloadTransport(),
                            files: FakeDownloadFiles = FakeDownloadFiles(),
                            store: MemoryDownloadFileStore = MemoryDownloadFileStore(),
                            network: FakeDownloadNetwork = FakeDownloadNetwork(),
                            settings: FakeDownloadSettings = FakeDownloadSettings(),
                            notifier: FakeDownloadNotifier = FakeDownloadNotifier(),
                            seeds: (any TrackSeedProviding)? = nil)
        -> (DownloadEngine, FakeDownloadTransport, FakeDownloadFiles, FakeDownloadNotifier,
            MemoryDownloadFileStore) {
        let records = DownloadRecordStore(files: store, diagnostics: FakeLyricsDiagnostics())
        let engine: DownloadEngine
        if let seeds {
            engine = DownloadEngine(streams: stream, transport: transport, files: files,
                                    records: records, network: network, settings: settings,
                                    notifier: notifier, diagnostics: FakeLyricsDiagnostics(),
                                    seeds: seeds)
        } else {
            engine = DownloadEngine(streams: stream, transport: transport, files: files,
                                    records: records, network: network, settings: settings,
                                    notifier: notifier, diagnostics: FakeLyricsDiagnostics())
        }
        return (engine, transport, files, notifier, store)
    }

    private func biliDownloadRow() -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform,
                                   raw: "MA1001"),
                       title: "雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                       duration: 0, coverURL: "https://img.example/bili-rainie.jpg",
                       platform: .local)
    }

    private func finishTransfer(_ engine: DownloadEngine, _ transport: FakeDownloadTransport,
                                _ files: FakeDownloadFiles, id: DownloadID,
                                bytes: Int = 300_000) async {
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        guard let path = await engine.items().first(where: { $0.id == id })?.localPath else {
            return XCTFail("下载中条目必须有目标路径")
        }
        await files.put(mp3Body(bytes: bytes), at: path)
        await transport.emit(.completed(id, path: path, bytes: Int64(bytes)))
    }

    func testEnqueueResolvesTransfersVerifiesAndPersists() async {
        let (engine, transport, files, notifier, store) =
            makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        let result = await engine.enqueue(downloadSong(), quality: .standard)
        guard case .queued(let id) = result else { return XCTFail("应入队，实际 \(result)") }
        await finishTransfer(engine, transport, files, id: id)
        let done = await DownloadTestSupport.waitStatus(engine, id, .completed)
        let snapshot = await engine.items()
        XCTAssertTrue(done, "应完成，实际 \(snapshot)")
        let item = await engine.items().first { $0.id == id }
        XCTAssertEqual(item?.track.title, "晴天")
        XCTAssertEqual(item?.actualQuality, .standard)
        XCTAssertEqual(item?.fileName, "周杰伦 - 晴天.mp3")
        let recorded = await store.raw(at: DownloadPolicies.recordsPath)
        XCTAssertNotNil(recorded, "完成后必须落盘")
        let reloaded = await DownloadRecordStore(files: store).load()
        XCTAssertEqual(reloaded.first?.status, .completed, "重新读盘仍是已完成")
        let notified = await notifier.completed
        XCTAssertEqual(notified.count, 1, "完成必须发一次通知")
    }

    /// 2026-12-30 T90 真机根因：`started = true` 提前置位 → 启动加载期间并发 `items()` 提前返回空列表
    /// （后台标签预取 targets 因此漏掉 681 首下载曲）。修法=并发调用等待加载完成。
    func testConcurrentItemsDuringStartWaitsForLoadedRecords() async {
        let store = GatedDownloadStore()
        let item = DownloadItem(track: downloadSong(), requestedQuality: .standard,
                                status: .completed,
                                fileName: "周杰伦 - 晴天.mp3",
                                localPath: "Download/Music/周杰伦 - 晴天.mp3")
        let record = DownloadRecordCodec.makeRecord(from: item)
        do {
            let envelope = Envelope(payload: [record], savedAt: Date())
            let data = try JSONEncoder().encode(envelope)
            try await store.seed(data, at: DownloadPolicies.recordsPath)
        } catch {
            return XCTFail("预置下载记录失败：\(error)")
        }
        let records = DownloadRecordStore(files: store, diagnostics: FakeLyricsDiagnostics())
        let engine = DownloadEngine(streams: FakeQualityStream(audio: resolvedAudio()),
                                    transport: FakeDownloadTransport(),
                                    files: FakeDownloadFiles(),
                                    records: records,
                                    network: FakeDownloadNetwork(),
                                    settings: FakeDownloadSettings(),
                                    notifier: FakeDownloadNotifier(),
                                    diagnostics: FakeLyricsDiagnostics())
        let starter = Task { await engine.start() }
        await DownloadTestSupport.wait { await store.hasReadWaiter() }
        let probe = DownloadItemsProbe()
        let itemsTask = Task { await probe.set(await engine.items()) }
        try? await Task.sleep(for: .milliseconds(120))
        let doneEarly = await probe.isDone()
        XCTAssertFalse(doneEarly, "start() 加载记录期间并发 items() 不得提前返回空列表")
        await store.releaseRead()
        await starter.value
        await itemsTask.value
        let items = await probe.items()
        XCTAssertEqual(items.count, 1, "并发 items() 必须等启动加载完成后返回真实记录")
        XCTAssertEqual(items.first?.status, .completed)
    }

    func testDeleteRemovesAudioAndSidecars() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await finishTransfer(engine, transport, files, id: id)
        _ = await DownloadTestSupport.waitStatus(engine, id, .completed)
        guard let item = await engine.items().first(where: { $0.id == id }),
              let fileName = item.fileName, let audioPath = item.localPath else {
            return XCTFail("完成后应有文件名和路径")
        }
        let coverPath = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
        let lyricsPath = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
        await files.put(Data("cover".utf8), at: coverPath)
        await files.put(Data("lyric".utf8), at: lyricsPath)

        await engine.delete(id)
        let audio = await files.data(at: audioPath)
        let cover = await files.data(at: coverPath)
        let lyrics = await files.data(at: lyricsPath)
        let items = await engine.items()

        XCTAssertNil(audio)
        XCTAssertNil(cover, "删除歌曲必须同时清理封面旁车")
        XCTAssertNil(lyrics, "删除歌曲必须同时清理歌词旁车")
        XCTAssertTrue(items.isEmpty)
    }

    func testLowerQualityWaitsForUserConfirmation() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 96, container: .m4a))
        let (engine, transport, _, _, _) = makeEngine(stream: stream)
        let result = await engine.enqueue(downloadSong(), quality: .lossless)
        guard case .queued(let id) = result else { return XCTFail("应入队") }
        let waiting = await DownloadTestSupport.waitStatus(engine, id, .awaitingConfirmation)
        XCTAssertTrue(waiting, "只有低档必须先停住等确认")
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "确认之前不许产生流量")
        await engine.confirm(id)
        let downloading = await DownloadTestSupport.waitStatus(engine, id, .downloading)
        XCTAssertTrue(downloading, "确认后开始下载")
        let asked = await stream.askedQualities
        XCTAssertEqual(asked, [.lossless], "只解用户选的那一档")
    }

    /// 2026-12-29：下载选档要等跨平台补源把所选档找出来，解析预算用 `TimeBudget.downloadResolve`（25s），
    /// 不能沿用播放首声 8s；否则搜索 + 慢腿/嗅探（实测各约 3.5s）后没有时间再去别家平台验真。
    func testResolveBudgetUsesDownloadResolveWindow() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 900, container: .flac))
        let (engine, _, _, _, _) = makeEngine(stream: stream)
        guard case .queued = await engine.enqueue(downloadSong(), quality: .lossless) else {
            return XCTFail("应入队")
        }
        await DownloadTestSupport.wait { !(await stream.remainingBudgets.isEmpty) }
        let remaining = await stream.remainingBudgets.first ?? .zero
        XCTAssertGreaterThan(remaining.timeInterval, 22,
                             "下载解析预算应为 downloadResolve(25s) 量级，不是播放 8s")
    }

    func testDeclineRemovesItemWithoutTransfer() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 96, container: .m4a))
        let (engine, transport, _, _, _) = makeEngine(stream: stream)
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .lossless) else {
            return XCTFail("应入队")
        }
        _ = await DownloadTestSupport.waitStatus(engine, id, .awaitingConfirmation)
        await engine.decline(id)
        await DownloadTestSupport.wait { await engine.items().isEmpty }
        let items = await engine.items()
        XCTAssertTrue(items.isEmpty, "拒绝后不留条目")
        let started = await transport.started
        XCTAssertTrue(started.isEmpty)
    }

    func testDoubleTapDoesNotCreateSecondRecord() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let first) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        guard case .queued(let second) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("第二次也必须给同一个 id")
        }
        XCTAssertEqual(first, second, "同一首正在下载 → 同一个记录")
        await finishTransfer(engine, transport, files, id: first)
        _ = await DownloadTestSupport.waitStatus(engine, first, .completed)
        let again = await engine.enqueue(downloadSong(), quality: .standard)
        guard case .alreadyDownloaded(let third) = again else {
            return XCTFail("已下载过应直接指回原记录，实际 \(again)")
        }
        XCTAssertEqual(third, first)
        let items = await engine.items()
        XCTAssertEqual(items.count, 1, "不许出现第二条记录")
    }

    func testCancelRemovesPartialFile() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        guard let path = await engine.items().first(where: { $0.id == id })?.localPath else {
            return XCTFail("应有目标路径")
        }
        await files.put(mp3Body(bytes: 1000), at: path)
        await engine.cancel(id)
        await DownloadTestSupport.wait { await engine.items().isEmpty }
        let exists = await files.exists(at: path)
        XCTAssertFalse(exists, "取消要删残文件")
        let cancelled = await transport.cancelled
        XCTAssertEqual(cancelled, [id], "传输层也要收到取消")
    }

    func testTransferFailureMarksFailedAndDoesNotAutoRetry() async {
        let (engine, transport, _, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        await transport.emit(.failed(id, .offline))
        let failed = await DownloadTestSupport.waitStatus(engine, id, .failed)
        XCTAssertTrue(failed)
        let item = await engine.items().first { $0.id == id }
        XCTAssertEqual(item?.failure, .offline)
        let starts = await transport.started
        XCTAssertEqual(starts.count, 1, "失败不许自动重试")
    }

    func testShortFileFailsVerificationAndDeletesResidual() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await finishTransfer(engine, transport, files, id: id, bytes: 10_000)
        let failed = await DownloadTestSupport.waitStatus(engine, id, .failed)
        XCTAssertTrue(failed, "实收 10KB 不到声明 300KB 的 95%，必须判失败")
        let item = await engine.items().first { $0.id == id }
        XCTAssertEqual(item?.failure, .verifyFailed)
        let path = item?.localPath ?? ""
        let exists = await files.exists(at: path)
        XCTAssertFalse(exists, "失败要删残文件")
    }

    func testMarkupBodyIsRejectedAsFakeHTTP200() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        guard let path = await engine.items().first(where: { $0.id == id })?.localPath else {
            return XCTFail("应有目标路径")
        }
        await files.put(Data("<html>404</html>".utf8), at: path)
        await transport.emit(.completed(id, path: path, bytes: 16))
        let failed = await DownloadTestSupport.waitStatus(engine, id, .failed)
        XCTAssertTrue(failed)
        let item = await engine.items().first { $0.id == id }
        XCTAssertEqual(item?.failure, .verifyFailed)
    }

    func testLocalFileIsAdoptedWithoutTransfer() async {
        let localURL = URL(fileURLWithPath: "/tmp/Download/Music/晴天.mp3")
        let files = FakeDownloadFiles()
        await files.put(mp3Body(bytes: 300_000), at: localURL.path)
        let audio = ResolvedAudio(url: localURL, backend: "localFile",
                                  facts: AudioFacts(container: .mp3, totalBytes: 300_000,
                                                    measuredKbps: 40, measuredDuration: 60,
                                                    method: .localFile),
                                  identity: .same(.exactTitle), origin: .localFile)
        let (engine, transport, _, _, _) = makeEngine(stream: FakeQualityStream(audio: audio),
                                                      files: files)
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        let adopted = await DownloadTestSupport.waitStatus(engine, id, .completed)
        XCTAssertTrue(adopted, "本地已有文件 → 直接登记完成")
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "已经是本地文件，不许再下")
    }

    func testCellularIsRejectedWhenWifiOnly() async {
        let (engine, transport, _, _, _) = makeEngine(
            stream: FakeQualityStream(audio: resolvedAudio()),
            network: FakeDownloadNetwork(cellular: true),
            settings: FakeDownloadSettings(wifiOnly: true)
        )
        let result = await engine.enqueue(downloadSong(), quality: .standard)
        XCTAssertEqual(result, .rejected(.cellularBlocked))
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "蜂窝下不许产生流量")
    }

    func testRelaunchMarksActiveDownloadInterrupted() async throws {
        let store = MemoryDownloadFileStore()
        let item = DownloadItem(track: downloadSong(), requestedQuality: .standard,
                                status: .downloading,
                                progress: DownloadProgress(receivedBytes: 1000, expectedBytes: 300_000),
                                fileName: "周杰伦 - 晴天.mp3",
                                localPath: "Download/Music/周杰伦 - 晴天.mp3")
        let record = DownloadRecordCodec.makeRecord(from: item)
        try await JSONFileStore(files: store).save([record], to: DownloadPolicies.recordsPath)
        let (engine, _, _, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()),
                                              store: store)
        await engine.start()
        let itemAfter = await engine.items().first
        XCTAssertEqual(itemAfter?.status, .failed)
        XCTAssertEqual(itemAfter?.failure, .interrupted, "冷启动要把在途任务标中断")
    }

    func testMissingFileIsMarked() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await finishTransfer(engine, transport, files, id: id)
        _ = await DownloadTestSupport.waitStatus(engine, id, .completed)
        guard let path = await engine.items().first?.localPath else { return XCTFail("应有路径") }
        await files.remove(at: path)
        await engine.refreshFilePresence()
        let item = await engine.items().first
        XCTAssertEqual(item?.fileMissing, true, "文件被删后行上要标文件丢失")
    }

    func testRetryFailedStartsAgain() async {
        let (engine, transport, _, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        await transport.emit(.failed(id, .offline))
        _ = await DownloadTestSupport.waitStatus(engine, id, .failed)
        let result = await engine.retry(id)
        XCTAssertEqual(result, .queued(id))
        await DownloadTestSupport.wait { await transport.started.count == 2 }
        let starts = await transport.started
        XCTAssertEqual(starts.count, 2, "手动重试要重新走一次传输")
    }

    func testProgressIsIgnoredOutsideDownloading() async {
        let (engine, transport, files, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        await finishTransfer(engine, transport, files, id: id)
        _ = await DownloadTestSupport.waitStatus(engine, id, .completed)
        await transport.emit(.progress(id, DownloadProgress(receivedBytes: 1, expectedBytes: 300_000)))
        try? await Task.sleep(nanoseconds: 100_000_000)
        let item = await engine.items().first
        XCTAssertEqual(item?.status, .completed)
        XCTAssertEqual(item?.progress.receivedBytes, 300_000, "已完成行不许再显示进度")
    }

    func testSaveLocationDelegatesAndRejectsUnwritable() async {
        let (engine, _, _, _, _) = makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        let before = await engine.saveLocation()
        XCTAssertTrue(before.isDefault)
        let moved = try? await engine.setSaveLocation(url: URL(fileURLWithPath: "/tmp/新文件夹"))
        XCTAssertEqual(moved?.isDefault, false)
        let rejected = await AssertThrows {
            _ = try await engine.setSaveLocation(url: URL(fileURLWithPath: "/tmp/readonly"))
        }
        XCTAssertEqual(rejected, .permissionDenied(.files))
        await engine.resetSaveLocation()
        let reset = await engine.saveLocation()
        XCTAssertTrue(reset.isDefault)
    }

    // MARK: - S2：B 站榜行下载走同一 seed 解析、展示身份原样、记录按行身份 round-trip

    func testBiliRowDownloadResolvesSeedAndKeepsDisplayIdentity() async {
        let row = biliDownloadRow()
        let stream = FakeQualityStream(audio: resolvedAudio())
        let seeds = FakeSeedProvider()
        let seed = TrackSeed(platform: .qq, platformID: "qq-77", title: "雨爱",
                             artists: ["杨丞琳"], album: "Rainie & Love", duration: 240,
                             coverURL: "https://img.example/seed.jpg")
        await seeds.set(.success(seed), for: row.id.key)
        let (engine, transport, files, _, store) = makeEngine(stream: stream, seeds: seeds)

        let result = await engine.enqueue(row, quality: .standard)
        guard case .queued(let id) = result else { return XCTFail("应入队，实际 \(result)") }
        await finishTransfer(engine, transport, files, id: id)
        let done = await DownloadTestSupport.waitStatus(engine, id, .completed)
        XCTAssertTrue(done, "B 站行下载应完成")

        let targets = await stream.targets
        XCTAssertEqual(targets.count, 1)
        XCTAssertEqual(targets[0].display, row, "下载 target.display 原样=榜单行")
        XCTAssertEqual(targets[0].seed, seed, "取流 seed 来自 TrackSeedProviding")
        XCTAssertEqual(targets[0].trackID, row.id)
        let requested = await seeds.requestedKeys
        XCTAssertEqual(requested, [row.id.key])

        // 落盘记录：展示身份 round-trip 原样；song.platform 用行身份平台（"bilibili"），便于本地回放定位
        let loadedOutcome = await JSONFileStore(files: store).load([DownloadRecord].self,
                                                                   from: DownloadPolicies.recordsPath)
        guard case .loaded(let records) = loadedOutcome else {
            return XCTFail("记录应可读，实际 \(loadedOutcome)")
        }
        XCTAssertEqual(records.first?.displayTrack, row)
        XCTAssertEqual(records.first?.song.platform, DiscoverSourceIDs.bilibiliTrackPlatform)
        XCTAssertEqual(records.first?.song.id, row.id,
                       "本地定位按 record.song.id == track 对齐行身份")
        let reloaded = await DownloadRecordStore(files: store).load()
        XCTAssertEqual(reloaded.first?.track, row, "重新读盘展示身份不变（不被解析结果回写）")
        XCTAssertEqual(reloaded.first?.track.coverURL, "https://img.example/bili-rainie.jpg")
    }

    func testBiliRowDownloadSeedFailureMarksFailedWithoutStreaming() async {
        let row = biliDownloadRow()
        let stream = FakeQualityStream(audio: resolvedAudio())
        let seeds = FakeSeedProvider()
        await seeds.set(.failure(.unknown(BiliSeedFailure.unresolved)), for: row.id.key)
        let (engine, _, _, _, _) = makeEngine(stream: stream, seeds: seeds)
        let result = await engine.enqueue(row, quality: .standard)
        guard case .queued(let id) = result else { return XCTFail("应入队，实际 \(result)") }
        let failed = await DownloadTestSupport.waitStatus(engine, id, .failed)
        XCTAssertTrue(failed, "解析失败应标失败（不静默丢、不重试循环）")
        let calls = await stream.targets
        XCTAssertTrue(calls.isEmpty, "解析失败不进 stream 取流")
        let item = await engine.items().first { $0.id == id }
        XCTAssertEqual(item?.failure, .unknown(BiliSeedFailure.unresolved))
    }

    // MARK: - 通知：入队/重试不请求权限（权限只在设置页开关打开时由中心请求）；仅完成后通知一次

    func testEnqueueDoesNotRequestNotificationAndCompletionNotifiesOnce() async {
        let (engine, transport, files, notifier, _) =
            makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        // 入队不触发通知（协议已无 prepare）：完成前不得有任何通知记录。
        try? await Task.sleep(nanoseconds: 100_000_000)
        let beforeCompletion = await notifier.completed
        XCTAssertTrue(beforeCompletion.isEmpty, "入队阶段不得发完成通知")

        await finishTransfer(engine, transport, files, id: id)
        let done = await DownloadTestSupport.waitStatus(engine, id, .completed)
        XCTAssertTrue(done, "通知是否可用不影响下载完成")
        await DownloadTestSupport.wait { await notifier.completed.count == 1 }
        let completed = await notifier.completed
        XCTAssertEqual(completed.count, 1, "完成通知只发一次")
        XCTAssertEqual(completed.first?.id, id)
        XCTAssertEqual(completed.first?.status, .completed)
    }

    func testExistingEntryAndRetryNotifyOnlyAfterActualCompletion() async {
        let (engine, transport, files, notifier, _) =
            makeEngine(stream: FakeQualityStream(audio: resolvedAudio()))
        guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("应入队")
        }
        guard case .queued(let duplicate) = await engine.enqueue(downloadSong(), quality: .standard) else {
            return XCTFail("重复入队应指回同一条")
        }
        XCTAssertEqual(duplicate, id, "已有条目走原路径，不新建任务")
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        await transport.emit(.failed(id, .offline))
        _ = await DownloadTestSupport.waitStatus(engine, id, .failed)
        let retried = await engine.retry(id)
        XCTAssertEqual(retried, .queued(id))
        await DownloadTestSupport.wait { await transport.started.count == 2 }
        try? await Task.sleep(nanoseconds: 100_000_000)

        let beforeCompletion = await notifier.completed
        XCTAssertTrue(beforeCompletion.isEmpty, "重复入队/失败/重试都不得发完成通知")
        await finishTransfer(engine, transport, files, id: id)
        _ = await DownloadTestSupport.waitStatus(engine, id, .completed)
        await DownloadTestSupport.wait { await notifier.completed.count == 1 }
        let completed = await notifier.completed
        XCTAssertEqual(completed.count, 1, "最终只按真实完成通知一次")
        XCTAssertEqual(completed.first?.id, id)
    }

    private func AssertThrows(_ body: () async throws -> Void) async -> AppFailure? {
        do {
            try await body()
            return nil
        } catch let failure as AppFailure {
            return failure
        } catch {
            return .unknown("unexpected")
        }
    }
}
