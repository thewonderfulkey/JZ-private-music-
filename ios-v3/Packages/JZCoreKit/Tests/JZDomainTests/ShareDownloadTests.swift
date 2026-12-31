import XCTest
import JZCore
@testable import JZDomain

/// T106 分享临时下载：三档成功、已下载同档/不同档、低档确认、取消/失败清理、
/// 主下载记录隔离、本地 origin 不删、removeShareTemp 越界守卫。
@MainActor
final class ShareDownloadTests: XCTestCase {
    private func makeEngine(stream: FakeQualityStream,
                            transport: FakeDownloadTransport = FakeDownloadTransport(),
                            files: FakeDownloadFiles = FakeDownloadFiles(),
                            store: MemoryDownloadFileStore = MemoryDownloadFileStore(),
                            network: FakeDownloadNetwork = FakeDownloadNetwork(),
                            settings: FakeDownloadSettings = FakeDownloadSettings(),
                            notifier: FakeDownloadNotifier = FakeDownloadNotifier())
        -> (DownloadEngine, FakeDownloadTransport, FakeDownloadFiles, FakeDownloadNotifier,
            MemoryDownloadFileStore) {
        let records = DownloadRecordStore(files: store, diagnostics: FakeLyricsDiagnostics())
        let engine = DownloadEngine(streams: stream, transport: transport, files: files,
                                    records: records, network: network, settings: settings,
                                    notifier: notifier, diagnostics: FakeLyricsDiagnostics())
        return (engine, transport, files, notifier, store)
    }

    private func secondSong() -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: "qq", raw: "song-2"), title: "稻香",
                       artists: ["周杰伦"], album: "魔杰座", duration: 60,
                       coverURL: nil, platform: .qq)
    }

    private func body(container: AudioContainer, bytes: Int) -> Data {
        var data = container == .flac ? Data("fLaC".utf8) : Data("ID3".utf8)
        if data.count < bytes {
            data.append(Data(repeating: 0, count: bytes - data.count))
        }
        return data
    }

    private func shareItem(_ engine: DownloadEngine, _ id: DownloadID) async -> DownloadItem? {
        await engine.shareItems().first { $0.id == id }
    }

    private func waitShareStatus(_ engine: DownloadEngine, _ id: DownloadID,
                                 _ status: DownloadStatus) async -> Bool {
        await DownloadTestSupport.wait {
            await engine.shareItems().first { $0.id == id }?.status == status
        }
        return await engine.shareItems().first { $0.id == id }?.status == status
    }

    private func finishShare(_ engine: DownloadEngine, _ transport: FakeDownloadTransport,
                             _ files: FakeDownloadFiles, id: DownloadID,
                             container: AudioContainer, bytes: Int) async {
        let downloading = await waitShareStatus(engine, id, .downloading)
        guard downloading else { return XCTFail("分享临时下载应进入 downloading") }
        guard let path = await shareItem(engine, id)?.localPath else {
            return XCTFail("分享临时项应有目标路径")
        }
        await files.put(body(container: container, bytes: bytes), at: path)
        await transport.emit(.completed(id, path: path, bytes: Int64(bytes)))
    }

    private func finishMain(_ engine: DownloadEngine, _ transport: FakeDownloadTransport,
                            _ files: FakeDownloadFiles, id: DownloadID,
                            container: AudioContainer, bytes: Int) async {
        await DownloadTestSupport.wait {
            await engine.items().first { $0.id == id }?.status == .downloading
        }
        guard let path = await engine.items().first(where: { $0.id == id })?.localPath else {
            return XCTFail("主下载应有目标路径")
        }
        await files.put(body(container: container, bytes: bytes), at: path)
        await transport.emit(.completed(id, path: path, bytes: Int64(bytes)))
    }

    // MARK: - 三档成功路径

    func testShareDownloadSucceedsForAllThreeTiersAndCleansTemp() async {
        let cases: [(QualityTier, Int64, AudioContainer, Int64)] = [
            (.standard, 40, .mp3, 300_000),
            (.high, 320, .mp3, 2_400_000),
            (.lossless, 900, .flac, 6_750_000),
        ]
        for (tier, kbps, container, totalBytes) in cases {
            let stream = FakeQualityStream(audio: resolvedAudio(kbps: kbps, container: container,
                                                                totalBytes: totalBytes))
            let (engine, transport, files, notifier, store) = makeEngine(stream: stream)
            let result = await engine.beginShareDownload(downloadSong(), quality: tier)
            guard case .started(let id) = result else {
                XCTFail("\(tier) 应启动分享临时下载，实际 \(result)")
                continue
            }
            await finishShare(engine, transport, files, id: id, container: container,
                              bytes: Int(totalBytes))
            let completed = await waitShareStatus(engine, id, .completed)
            XCTAssertTrue(completed, "\(tier) 应完成")
            let item = await shareItem(engine, id)
            XCTAssertEqual(item?.actualQuality, tier)
            XCTAssertEqual(item?.requestedQuality, tier)
            XCTAssertTrue(item?.localPath?.contains("JZShare") == true,
                          "分享临时文件必须在独立 JZShare 临时目录：\(String(describing: item?.localPath))")
            guard let path = item?.localPath else { continue }
            let existsBefore = await files.exists(at: path)
            XCTAssertTrue(existsBefore)
            let mainBefore = await engine.items()
            XCTAssertTrue(mainBefore.isEmpty, "分享临时项不得进主下载列表")
            let notifiedBefore = await notifier.completed
            XCTAssertTrue(notifiedBefore.isEmpty, "分享临时项不得发下载完成通知")
            let recorded = await store.raw(at: DownloadPolicies.recordsPath)
            XCTAssertNil(recorded, "分享临时项不得进下载记录")

            await engine.finishShareDownload(id)
            let existsAfter = await files.exists(at: path)
            XCTAssertFalse(existsAfter, "finish 后必须删除分享临时文件")
            let shareAfter = await engine.shareItems()
            XCTAssertTrue(shareAfter.isEmpty, "finish 后临时项应移除")
            let mainAfter = await engine.items()
            XCTAssertTrue(mainAfter.isEmpty, "主下载列表仍为空")
        }
    }

    // MARK: - 已下载：同档直发 / 不同档提示

    func testDownloadedSameQualityUsesExistingAndNeverDeletes() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 320, container: .mp3,
                                                            totalBytes: 2_400_000))
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        guard case .queued(let mainID) = await engine.enqueue(downloadSong(), quality: .high) else {
            return XCTFail("主下载应入队")
        }
        await finishMain(engine, transport, files, id: mainID, container: .mp3, bytes: 2_400_000)
        await DownloadTestSupport.wait {
            await engine.items().first { $0.id == mainID }?.status == .completed
        }
        guard let mainPath = await engine.items().first(where: { $0.id == mainID })?.localPath else {
            return XCTFail("主下载应有文件")
        }
        let startsBefore = await transport.started.count
        let existing = await engine.beginShareDownload(downloadSong(), quality: .high)
        guard case .useExisting(let file) = existing else {
            return XCTFail("同档应直接使用已下载文件，实际 \(existing)")
        }
        XCTAssertEqual(file.quality, .high)
        XCTAssertEqual(file.fileName, "周杰伦 - 晴天.mp3")
        let startsAfter = await transport.started.count
        XCTAssertEqual(startsAfter, startsBefore, "同档分享不得再下载")
        let shareItems = await engine.shareItems()
        XCTAssertTrue(shareItems.isEmpty, "同档分享不得建临时项")
        let exists = await files.exists(at: mainPath)
        XCTAssertTrue(exists, "已下载文件不能被删")
        let mainItem = await engine.items().first { $0.id == mainID }
        XCTAssertEqual(mainItem?.status, .completed)
    }

    func testDownloadedDifferentQualityReturnsMismatchWithoutDownload() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 320, container: .mp3,
                                                            totalBytes: 2_400_000))
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        guard case .queued(let mainID) = await engine.enqueue(downloadSong(), quality: .high) else {
            return XCTFail("主下载应入队")
        }
        await finishMain(engine, transport, files, id: mainID, container: .mp3, bytes: 2_400_000)
        await DownloadTestSupport.wait {
            await engine.items().first { $0.id == mainID }?.status == .completed
        }
        guard let mainPath = await engine.items().first(where: { $0.id == mainID })?.localPath else {
            return XCTFail("主下载应有文件")
        }
        let startsBefore = await transport.started.count
        let mismatch = await engine.beginShareDownload(downloadSong(), quality: .lossless)
        guard case .qualityMismatch(let downloaded) = mismatch else {
            return XCTFail("不同档应返回 qualityMismatch，实际 \(mismatch)")
        }
        XCTAssertEqual(downloaded, .high)
        let startsAfter = await transport.started.count
        XCTAssertEqual(startsAfter, startsBefore, "不同档不得偷偷下载")
        let shareItems = await engine.shareItems()
        XCTAssertTrue(shareItems.isEmpty, "不同档不得建临时项")
        let exists = await files.exists(at: mainPath)
        XCTAssertTrue(exists, "已下载文件不能被删")
        let mainItem = await engine.items().first { $0.id == mainID }
        XCTAssertEqual(mainItem?.status, .completed)
    }

    // MARK: - 低档确认

    func testLowerQualityAsksForConfirmationThenCompletes() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 40, container: .mp3,
                                                            totalBytes: 300_000))
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        let result = await engine.beginShareDownload(downloadSong(), quality: .lossless)
        guard case .started(let id) = result else { return XCTFail("应启动临时下载") }
        let waiting = await waitShareStatus(engine, id, .awaitingConfirmation)
        XCTAssertTrue(waiting, "来源只有低档时必须停在 awaitingConfirmation")
        let waitingItem = await shareItem(engine, id)
        XCTAssertEqual(waitingItem?.requestedQuality, .lossless)
        XCTAssertEqual(waitingItem?.actualQuality, .standard)
        let startedBefore = await transport.started
        XCTAssertTrue(startedBefore.isEmpty, "确认前不得产生流量")

        await engine.confirmShareDownload(id)
        await finishShare(engine, transport, files, id: id, container: .mp3, bytes: 300_000)
        let completed = await waitShareStatus(engine, id, .completed)
        XCTAssertTrue(completed, "确认后按低档完成")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.actualQuality, .standard)
        XCTAssertEqual(item?.confirmedLowerQuality, true)
        guard let path = item?.localPath else { return XCTFail("应有临时路径") }
        await engine.finishShareDownload(id)
        let exists = await files.exists(at: path)
        XCTAssertFalse(exists, "完成分享后删临时文件")
    }

    func testDeclineLowQualityCleansTempWithoutTransfer() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 40, container: .mp3,
                                                            totalBytes: 300_000))
        let (engine, transport, _, _, _) = makeEngine(stream: stream)
        let result = await engine.beginShareDownload(downloadSong(), quality: .high)
        guard case .started(let id) = result else { return XCTFail("应启动临时下载") }
        let waiting = await waitShareStatus(engine, id, .awaitingConfirmation)
        XCTAssertTrue(waiting)
        let startedBefore = await transport.started
        XCTAssertTrue(startedBefore.isEmpty)
        await engine.declineShareDownload(id)
        let items = await engine.shareItems()
        XCTAssertTrue(items.isEmpty, "拒绝后临时项清理")
        let startedAfter = await transport.started
        XCTAssertTrue(startedAfter.isEmpty, "拒绝后不得传输")
    }

    // MARK: - 取消 / 失败清理

    func testCancelRemovesShareTempAndDoesNotTouchMainDownload() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        let result = await engine.beginShareDownload(downloadSong(), quality: .standard)
        guard case .started(let id) = result else { return XCTFail("应启动临时下载") }
        await DownloadTestSupport.wait {
            await engine.shareItems().first { $0.id == id }?.status == .downloading
        }
        guard let path = await shareItem(engine, id)?.localPath else {
            return XCTFail("应有临时路径")
        }
        await files.put(mp3Body(bytes: 1000), at: path)
        await engine.cancelShareDownload(id)
        let items = await engine.shareItems()
        XCTAssertTrue(items.isEmpty)
        let exists = await files.exists(at: path)
        XCTAssertFalse(exists, "取消要清理临时文件")
        let cancelled = await transport.cancelled
        XCTAssertEqual(cancelled, [id])
    }

    func testFailureRemovesTempAndKeepsFailureForUI() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        let result = await engine.beginShareDownload(downloadSong(), quality: .standard)
        guard case .started(let id) = result else { return XCTFail("应启动临时下载") }
        await DownloadTestSupport.wait {
            await engine.shareItems().first { $0.id == id }?.status == .downloading
        }
        guard let path = await shareItem(engine, id)?.localPath else {
            return XCTFail("应有临时路径")
        }
        await files.put(mp3Body(bytes: 1000), at: path)
        await transport.emit(.failed(id, .offline))
        let failed = await waitShareStatus(engine, id, .failed)
        XCTAssertTrue(failed)
        let exists = await files.exists(at: path)
        XCTAssertFalse(exists, "失败要清理残文件")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.failure, .offline)
        await engine.finishShareDownload(id)
        let after = await engine.shareItems()
        XCTAssertTrue(after.isEmpty)
    }

    // MARK: - 主下载/记录/通知隔离

    func testShareTempIsIsolatedFromMainDownloadsRecordsAndNotifications() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 40, container: .mp3,
                                                            totalBytes: 300_000))
        let (engine, transport, files, notifier, store) = makeEngine(stream: stream)
        let shareResult = await engine.beginShareDownload(downloadSong(), quality: .standard)
        guard case .started(let shareID) = shareResult else { return XCTFail("应启动临时下载") }
        await finishShare(engine, transport, files, id: shareID, container: .mp3, bytes: 300_000)
        let shareDone = await waitShareStatus(engine, shareID, .completed)
        XCTAssertTrue(shareDone)

        let mainResult = await engine.enqueue(secondSong(), quality: .standard)
        guard case .queued(let mainID) = mainResult else { return XCTFail("主下载应入队") }
        await finishMain(engine, transport, files, id: mainID, container: .mp3, bytes: 300_000)
        await DownloadTestSupport.wait {
            await engine.items().first { $0.id == mainID }?.status == .completed
        }

        let mainItems = await engine.items()
        XCTAssertEqual(mainItems.map(\.id), [mainID], "主下载列表只含主下载")
        XCTAssertEqual(mainItems.first?.track.title, "稻香")
        let shareItems = await engine.shareItems()
        XCTAssertEqual(shareItems.map(\.id), [shareID], "分享临时项只在独立分享流")
        let notified = await notifier.completed
        XCTAssertEqual(notified.map(\.id), [mainID], "通知只发主下载完成")
        let loaded = await DownloadRecordStore(files: store).load()
        XCTAssertEqual(loaded.map(\.id), [mainID], "落盘记录只含主下载")
        guard let mainPath = mainItems.first?.localPath else {
            return XCTFail("主下载应有文件")
        }
        await engine.finishShareDownload(shareID)
        let mainExists = await files.exists(at: mainPath)
        XCTAssertTrue(mainExists, "清分享临时文件不得碰主下载文件")
    }

    // MARK: - 本地 origin 只分享不删除

    func testLocalOriginShareCanBeSharedButIsNeverDeleted() async {
        let localPath = "/tmp/cache/song.mp3"
        let files = FakeDownloadFiles()
        await files.put(mp3Body(bytes: 300_000), at: localPath)
        let audio = ResolvedAudio(url: URL(fileURLWithPath: localPath), backend: "localFile",
                                  facts: AudioFacts(container: .mp3, totalBytes: 300_000,
                                                    measuredKbps: 40, measuredDuration: 60,
                                                    method: .localFile),
                                  identity: .same(.exactTitle), origin: .playbackCache)
        let stream = FakeQualityStream(audio: audio)
        let (engine, transport, _, _, _) = makeEngine(stream: stream, files: files)
        let result = await engine.beginShareDownload(downloadSong(), quality: .standard)
        guard case .started(let id) = result else { return XCTFail("应启动分享") }
        let completed = await waitShareStatus(engine, id, .completed)
        XCTAssertTrue(completed, "本地 origin 直接完成可分享")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.origin, .playbackCache)
        XCTAssertEqual(item?.localPath, localPath)
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "本地 origin 不再传输")
        await engine.finishShareDownload(id)
        let items = await engine.shareItems()
        XCTAssertTrue(items.isEmpty)
        let exists = await files.exists(at: localPath)
        XCTAssertTrue(exists, "本地 origin 文件绝不能被分享清理删除")
    }

    // MARK: - 越界删除守卫 / 启动清理

    func testRemoveShareTempRefusesPathsOutsideShareRoot() async {
        let files = FakeDownloadFiles()
        await files.put(Data("user".utf8), at: "Download/Music/user.mp3")
        let relativeRemoved = await files.removeShareTemp(at: "Download/Music/user.mp3")
        XCTAssertFalse(relativeRemoved)
        let userExists = await files.exists(at: "Download/Music/user.mp3")
        XCTAssertTrue(userExists)

        let traversalRemoved = await files.removeShareTemp(
            at: "/tmp/JZShare/../Download/Music/user.mp3")
        XCTAssertFalse(traversalRemoved, ".. 越界路径不得删除")
        let userStillExists = await files.exists(at: "Download/Music/user.mp3")
        XCTAssertTrue(userStillExists)

        let prefixRemoved = await files.removeShareTemp(at: "/tmp/JZShare-evil/user.mp3")
        XCTAssertFalse(prefixRemoved, "同前缀的兄弟目录不得删除")
    }

    func testCleanupShareTempsOnlyRemovesShareRoot() async {
        let files = FakeDownloadFiles()
        await files.put(Data("user".utf8), at: "Download/Music/user.mp3")
        let sharePath = "/tmp/JZShare/request-1/entry.mp3"
        await files.put(Data("temp".utf8), at: sharePath)
        await files.cleanupShareTemps()
        let shareExists = await files.exists(at: sharePath)
        XCTAssertFalse(shareExists, "启动清理要删遗留分享临时文件")
        let userExists = await files.exists(at: "Download/Music/user.mp3")
        XCTAssertTrue(userExists, "启动清理不得碰用户下载目录")
    }
}
