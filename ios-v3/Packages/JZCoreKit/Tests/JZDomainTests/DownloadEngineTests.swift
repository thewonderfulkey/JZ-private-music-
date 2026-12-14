import XCTest
import JZCore
@testable import JZDomain

@MainActor
final class DownloadEngineTests: XCTestCase {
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
