import XCTest
import JZCore
@testable import JZDomain

/// T106/T108 分享临时下载：自动取最高可用音质（实际不够自动降档、不再等确认）、
/// 已下载任意档直接使用、取消/失败清理、主下载记录隔离、本地 origin 不删、removeShareTemp 越界守卫。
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

    // MARK: - T108：分享取流跟播放同一口径（先返回什么音质就分享什么，不按档位召回全部源）

    func testShareResolvesLikePlaybackAndAutoAcceptsActualQuality() async {
        // 取流先返回的实际档位可能是无损/320K/128K（含 97K 这类实测低码率）——取到什么就分享什么，
        // 较低档不再等用户确认；且只走播放的 intent 取流入口（不按档位召回全部源排序）。
        let cases: [(QualityTier, Int64, AudioContainer, Int64)] = [
            (.lossless, 900, .flac, 6_750_000),
            (.high, 320, .mp3, 2_400_000),
            (.standard, 98, .m4a, 300_000),
        ]
        for (tier, kbps, container, totalBytes) in cases {
            let stream = FakeQualityStream(audio: resolvedAudio(kbps: kbps, container: container,
                                                                totalBytes: totalBytes))
            let (engine, transport, files, notifier, store) = makeEngine(stream: stream)
            let result = await engine.beginShareDownload(downloadSong())
            guard case .started(let id) = result else {
                XCTFail("\(tier) 应启动分享临时下载，实际 \(result)")
                continue
            }
            // 解析完成后直接进入 downloading：低档不弹确认、不停在 awaitingConfirmation。
            let downloading = await waitShareStatus(engine, id, .downloading)
            XCTAssertTrue(downloading, "\(tier) 应自动接受实际档位并直接开始下载")
            let asked = await stream.askedQualities
            XCTAssertTrue(asked.isEmpty, "分享不得走按档位取流（resolve(quality:)）——会召回全部源排序")
            let targets = await stream.targets
            XCTAssertEqual(targets.count, 1, "分享应与播放一样只解析一个目标（先到先用）")
            await finishShare(engine, transport, files, id: id, container: container,
                              bytes: Int(totalBytes))
            let completed = await waitShareStatus(engine, id, .completed)
            XCTAssertTrue(completed, "\(tier) 应完成")
            let item = await shareItem(engine, id)
            XCTAssertEqual(item?.actualQuality, tier)
            XCTAssertEqual(item?.requestedQuality, StreamPolicies.playbackQuality,
                           "分享请求档与播放默认档同一真源")
            XCTAssertEqual(item?.confirmedLowerQuality, tier == .standard,
                           "低于播放默认档时由引擎自动接受（不再等用户确认）")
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

    // MARK: - T108：播放缓存命中 → 直接复制到临时目录（不重新取流、不动缓存原件）

    func testPlaybackCacheIsCopiedToShareTempWithoutRefetchOrDeletingCache() async {
        let cachePath = "/tmp/Caches/Media/song-key.mp3"
        let files = FakeDownloadFiles()
        await files.put(mp3Body(bytes: 2_400_000), at: cachePath)
        let audio = ResolvedAudio(url: URL(fileURLWithPath: cachePath), backend: "playbackCache",
                                  facts: AudioFacts(container: .mp3, totalBytes: 2_400_000,
                                                    measuredKbps: 320, measuredDuration: 60,
                                                    method: .localFile),
                                  identity: .same(.exactTitle), origin: .playbackCache)
        let stream = FakeQualityStream(audio: audio)
        let (engine, transport, _, notifier, store) = makeEngine(stream: stream, files: files)
        let result = await engine.beginShareDownload(downloadSong())
        guard case .started(let id) = result else { return XCTFail("应启动分享") }
        let completed = await waitShareStatus(engine, id, .completed)
        XCTAssertTrue(completed, "缓存命中应直接完成（不重新取流）")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.origin, .playbackCache)
        XCTAssertTrue(item?.localPath?.contains("JZShare") == true,
                      "分享缓存要复制到 JZShare 临时副本，不能直接用缓存原件：\(String(describing: item?.localPath))")
        XCTAssertNotEqual(item?.localPath, cachePath)
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "缓存命中不得再发下载请求（不重新取流）")
        let asked = await stream.askedQualities
        XCTAssertTrue(asked.isEmpty)
        let cacheExists = await files.exists(at: cachePath)
        XCTAssertTrue(cacheExists, "播放缓存原件绝不能被分享清理删掉")
        let tempExists = await files.exists(at: item?.localPath ?? "")
        XCTAssertTrue(tempExists, "临时副本应存在")

        let mainItems = await engine.items()
        XCTAssertTrue(mainItems.isEmpty, "分享缓存副本不得进主下载列表")
        let notified = await notifier.completed
        XCTAssertTrue(notified.isEmpty)
        let recorded = await store.raw(at: DownloadPolicies.recordsPath)
        XCTAssertNil(recorded)

        await engine.finishShareDownload(id)
        let cacheAfter = await files.exists(at: cachePath)
        XCTAssertTrue(cacheAfter, "清理分享副本不得删播放缓存")
        let tempAfter = await files.exists(at: item?.localPath ?? "")
        XCTAssertFalse(tempAfter, "分享结束/取消后删临时副本")
    }

    // MARK: - T118：Wi-Fi-only + 蜂窝：已缓存可直接分享，未缓存才拦

    func testCachedShareBypassesWifiOnlyCellularBlock() async {
        let cachePath = "/tmp/Caches/Media/song-key.mp3"
        let files = FakeDownloadFiles()
        await files.put(mp3Body(bytes: 2_400_000), at: cachePath)
        let cached = ResolvedAudio(url: URL(fileURLWithPath: cachePath),
                                   backend: "playbackCache",
                                   facts: AudioFacts(container: .mp3, totalBytes: 2_400_000,
                                                     measuredKbps: 320, measuredDuration: 60,
                                                     method: .localFile),
                                   identity: .same(.exactTitle), origin: .playbackCache)
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 320, container: .mp3),
                                       cachedAudio: cached)
        let (engine, transport, _, _, _) = makeEngine(
            stream: stream, files: files,
            network: FakeDownloadNetwork(cellular: true),
            settings: FakeDownloadSettings(wifiOnly: true))

        let result = await engine.beginShareDownload(downloadSong())
        guard case .started(let id) = result else {
            return XCTFail("正在播放（已缓存）应能直接分享，不能被 Wi-Fi-only+蜂窝拒绝：\(result)")
        }
        let completed = await waitShareStatus(engine, id, .completed)
        XCTAssertTrue(completed, "缓存命中应直接完成分享（不需要网络）")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.origin, .playbackCache)
        XCTAssertTrue(item?.localPath?.contains("JZShare") == true,
                      "缓存命中仍复制到 JZShare 临时副本：\(String(describing: item?.localPath))")

        let checks = await stream.localCacheChecks
        XCTAssertEqual(checks, 1, "分享应先检查本地/播放缓存")
        let targets = await stream.targets
        XCTAssertTrue(targets.isEmpty, "缓存命中不得进入联网取流")
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "缓存命中不得发下载请求")
    }

    func testUncachedShareStillBlockedByWifiOnlyOnCellular() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 320, container: .mp3))
        let (engine, transport, _, _, _) = makeEngine(
            stream: stream,
            network: FakeDownloadNetwork(cellular: true),
            settings: FakeDownloadSettings(wifiOnly: true))

        let result = await engine.beginShareDownload(downloadSong())
        guard case .started(let id) = result else { return XCTFail("应创建分享临时项再判定") }
        let failed = await waitShareStatus(engine, id, .failed)
        XCTAssertTrue(failed, "未缓存 + 蜂窝 + 仅 Wi-Fi 下载：需要联网下载时仍应拦下")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.failure, .cellularBlocked)
        let checks = await stream.localCacheChecks
        XCTAssertEqual(checks, 1, "拦截前应先确认本地/缓存是否命中")
        let targets = await stream.targets
        XCTAssertTrue(targets.isEmpty, "被拦下前不得联网取流")
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "被拦下时不得发下载请求")
        await engine.finishShareDownload(id)
    }

    // MARK: - 已下载：任意档位直接发、不删

    func testDownloadedFileIsUsedDirectlyRegardlessOfQualityAndNeverDeleted() async {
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
        let existing = await engine.beginShareDownload(downloadSong())
        guard case .useExisting(let file) = existing else {
            return XCTFail("已下载应直接使用（不再比档位），实际 \(existing)")
        }
        XCTAssertEqual(file.quality, .high)
        XCTAssertEqual(file.fileName, "周杰伦 - 晴天.mp3")
        let startsAfter = await transport.started.count
        XCTAssertEqual(startsAfter, startsBefore, "已下载直发不得再下载")
        let shareItems = await engine.shareItems()
        XCTAssertTrue(shareItems.isEmpty, "已下载直发不得建临时项")
        let exists = await files.exists(at: mainPath)
        XCTAssertTrue(exists, "已下载文件不能被删")
        let mainItem = await engine.items().first { $0.id == mainID }
        XCTAssertEqual(mainItem?.status, .completed)
    }

    // MARK: - 自动降档（不再询问）

    func testLowerQualityIsAutoAcceptedWithoutConfirmation() async {
        let stream = FakeQualityStream(audio: resolvedAudio(kbps: 40, container: .mp3,
                                                            totalBytes: 300_000))
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        let result = await engine.beginShareDownload(downloadSong())
        guard case .started(let id) = result else { return XCTFail("应启动临时下载") }
        let downloading = await waitShareStatus(engine, id, .downloading)
        XCTAssertTrue(downloading, "来源只有低档时必须自动接受并开始下载（不询问、不停在确认）")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.requestedQuality, StreamPolicies.playbackQuality)
        XCTAssertEqual(item?.actualQuality, .standard)
        XCTAssertEqual(item?.confirmedLowerQuality, true)
        await finishShare(engine, transport, files, id: id, container: .mp3, bytes: 300_000)
        let completed = await waitShareStatus(engine, id, .completed)
        XCTAssertTrue(completed, "自动降档后按实际档完成")
        guard let path = await shareItem(engine, id)?.localPath else { return XCTFail("应有临时路径") }
        await engine.finishShareDownload(id)
        let exists = await files.exists(at: path)
        XCTAssertFalse(exists, "完成分享后删临时文件")
    }

    // MARK: - 取消 / 失败清理

    func testCancelRemovesShareTempAndDoesNotTouchMainDownload() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let (engine, transport, files, _, _) = makeEngine(stream: stream)
        let result = await engine.beginShareDownload(downloadSong())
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
        let result = await engine.beginShareDownload(downloadSong())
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
        let shareResult = await engine.beginShareDownload(downloadSong())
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

    // MARK: - 本地文件 origin 只分享不删除

    func testLocalFileOriginShareCanBeSharedButIsNeverDeleted() async {
        let localPath = "/tmp/Music/user.mp3"
        let files = FakeDownloadFiles()
        await files.put(mp3Body(bytes: 300_000), at: localPath)
        let audio = ResolvedAudio(url: URL(fileURLWithPath: localPath), backend: "localFile",
                                  facts: AudioFacts(container: .mp3, totalBytes: 300_000,
                                                    measuredKbps: 40, measuredDuration: 60,
                                                    method: .localFile),
                                  identity: .same(.exactTitle), origin: .localFile)
        let stream = FakeQualityStream(audio: audio)
        let (engine, transport, _, _, _) = makeEngine(stream: stream, files: files)
        let result = await engine.beginShareDownload(downloadSong())
        guard case .started(let id) = result else { return XCTFail("应启动分享") }
        let completed = await waitShareStatus(engine, id, .completed)
        XCTAssertTrue(completed, "本地文件直接完成可分享")
        let item = await shareItem(engine, id)
        XCTAssertEqual(item?.origin, .localFile)
        XCTAssertEqual(item?.localPath, localPath)
        let started = await transport.started
        XCTAssertTrue(started.isEmpty, "本地文件不再传输")
        await engine.finishShareDownload(id)
        let items = await engine.shareItems()
        XCTAssertTrue(items.isEmpty)
        let exists = await files.exists(at: localPath)
        XCTAssertTrue(exists, "本地文件绝不能被分享清理删除")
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
