import Foundation
import XCTest
import JZCore
@testable import JZDomain

private actor LUApplier: LosslessUpgradeApplying {
    private(set) var items: [DownloadItem]
    private(set) var applied: [LosslessUpgradeReplacement] = []
    private let applyResult: Bool

    init(items: [DownloadItem], applyResult: Bool = true) {
        self.items = items
        self.applyResult = applyResult
    }

    func losslessUpgradeCandidates() async -> [DownloadItem] {
        items.filter { LosslessUpgradeRules.isCandidate($0) }
    }

    func applyLosslessUpgrade(_ replacement: LosslessUpgradeReplacement) async -> Bool {
        guard applyResult else { return false }
        applied.append(replacement)
        return true
    }
}

private func luTrack(_ index: Int) -> DisplayedTrack {
    let name = "歌手 - 歌\(index).mp3"
    return DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue, raw: name),
                          title: "歌\(index)", artists: ["歌手"], album: "专辑",
                          duration: 3, coverURL: nil, platform: .local)
}

private func luItem(_ index: Int, container: AudioContainer = .mp3) -> DownloadItem {
    let track = luTrack(index)
    return DownloadItem(track: track, requestedQuality: .standard, container: container,
                        status: .completed, fileName: "歌手 - 歌\(index).mp3",
                        localPath: DownloadPolicies.musicDirectory + "/歌手 - 歌\(index).mp3",
                        origin: .localFile)
}

private func luLosslessAudio() -> ResolvedAudio {
    ResolvedAudio(url: URL(string: "https://cdn.example.com/a.flac")!,
                  backend: "test-backend",
                  facts: AudioFacts(container: .flac, totalBytes: 400_000,
                                    measuredKbps: 1_000, measuredDuration: 3,
                                    method: .rangeSniff),
                  identity: .same(.exactTitle), origin: .network,
                  headers: ["Referer": "https://example.com/"])
}

private func luFlacBytes() -> Data {
    var data = Data("fLaC".utf8)
    data.append(Data(repeating: 1, count: 400_000 - data.count))
    return data
}

private func luWait(_ condition: @escaping () async -> Bool) async {
    for _ in 0..<300 {
        if await condition() { return }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
}

private func luEngine(applier: LUApplier,
                      audio: ResolvedAudio? = nil,
                      failure: AppFailure? = nil,
                      files: FakeDownloadFiles = FakeDownloadFiles(),
                      transport: FakeDownloadTransport = FakeDownloadTransport(),
                      network: FakeDownloadNetwork = FakeDownloadNetwork(),
                      settings: FakeDownloadSettings = FakeDownloadSettings())
    -> LosslessUpgradeEngine {
    let stream: FakeQualityStream
    if let audio {
        stream = FakeQualityStream(audio: audio)
    } else {
        stream = FakeQualityStream(failure: failure ?? .noSource)
    }
    return LosslessUpgradeEngine(applier: applier, streams: stream,
                                 seeds: IdentityTrackSeedProvider(),
                                 transport: transport, files: files,
                                 network: network, settings: settings,
                                 diagnostics: FakeLyricsDiagnostics())
}

final class LosslessUpgradeTests: XCTestCase {
    func testRulesCandidateOnlyCompletedKnownLossyContainers() {
        XCTAssertTrue(LosslessUpgradeRules.isCandidate(luItem(1, container: .mp3)))
        XCTAssertTrue(LosslessUpgradeRules.isCandidate(luItem(1, container: .m4a)))
        XCTAssertFalse(LosslessUpgradeRules.isCandidate(luItem(1, container: .flac)))
        XCTAssertFalse(LosslessUpgradeRules.isCandidate(luItem(1, container: .wav)))
        XCTAssertFalse(LosslessUpgradeRules.isCandidate(luItem(1, container: .unknown)))
        var queued = luItem(1)
        queued.status = .queued
        XCTAssertFalse(LosslessUpgradeRules.isCandidate(queued))
        var missing = luItem(1)
        missing.fileMissing = true
        XCTAssertFalse(LosslessUpgradeRules.isCandidate(missing))
    }

    func testUpgradeReplacesOnlyAfterVerifiedLosslessDownload() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let files = FakeDownloadFiles()
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, audio: luLosslessAudio(),
                              files: files, transport: transport)
        let task = Task { await engine.losslessUpgrade([item.track.id]) }
        await luWait { await transport.started.count == 1 }
        let transfer = await transport.started[0]
        XCTAssertEqual(transfer.destinationPath, "Download/Music/歌手 - 歌1.flac")
        await files.put(luFlacBytes(), at: transfer.destinationPath)
        await transport.emit(.completed(transfer.id, path: transfer.destinationPath,
                                        bytes: 400_000))
        let report = await task.value
        XCTAssertEqual(report.upgraded, [item.track.id])
        XCTAssertTrue(report.keptNoLossless.isEmpty)
        XCTAssertTrue(report.failed.isEmpty)
        XCTAssertTrue(report.isSuccess)
        let applied = await applier.applied
        XCTAssertEqual(applied.count, 1)
        XCTAssertEqual(applied.first?.container, .flac)
        XCTAssertEqual(applied.first?.fileName, "歌手 - 歌1.flac")
        XCTAssertEqual(applied.first?.localPath, "Download/Music/歌手 - 歌1.flac")
        XCTAssertEqual(applied.first?.receivedBytes, 400_000)
        let exists = await files.exists(at: "Download/Music/歌手 - 歌1.flac")
        XCTAssertTrue(exists)
    }

    func testBelowLosslessKeepsOriginalAndNeverStartsTransfer() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let files = FakeDownloadFiles()
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier,
                              audio: resolvedAudio(kbps: 320, container: .mp3),
                              files: files, transport: transport)
        let report = await engine.losslessUpgrade([item.track.id])
        XCTAssertEqual(report.keptNoLossless.map(\.trackID), [item.track.id])
        XCTAssertEqual(report.keptNoLossless.first?.title, "歌1")
        XCTAssertTrue(report.upgraded.isEmpty)
        XCTAssertTrue(report.failed.isEmpty)
        let started = await transport.started
        XCTAssertTrue(started.isEmpty)
        let applied = await applier.applied
        XCTAssertTrue(applied.isEmpty)
    }

    func testNoSourceKeepsOriginalAndContinues() async {
        let first = luItem(1)
        let second = luItem(2)
        let applier = LUApplier(items: [first, second])
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, failure: .noSource, transport: transport)
        let report = await engine.losslessUpgrade([])
        XCTAssertEqual(report.keptNoLossless.count, 2)
        XCTAssertTrue(report.failed.isEmpty)
        XCTAssertFalse(report.stopped)
        let started = await transport.started
        XCTAssertTrue(started.isEmpty)
    }

    func testOfflineStopsBatchAndKeepsLaterItemsUntouched() async {
        let first = luItem(1)
        let second = luItem(2)
        let applier = LUApplier(items: [first, second])
        let engine = luEngine(applier: applier, failure: .offline)
        let report = await engine.losslessUpgrade([])
        XCTAssertEqual(report.failed.count, 1)
        XCTAssertEqual(report.failed.first?.trackID, first.track.id)
        XCTAssertEqual(report.failed.first?.failure, .offline)
        XCTAssertTrue(report.stopped)
        XCTAssertTrue(report.keptNoLossless.isEmpty)
        XCTAssertTrue(report.upgraded.isEmpty)
        let applied = await applier.applied
        XCTAssertTrue(applied.isEmpty)
    }

    func testWifiOnlyCellularBlocksWholeBatch() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, audio: luLosslessAudio(),
                              transport: transport,
                              network: FakeDownloadNetwork(cellular: true),
                              settings: FakeDownloadSettings(wifiOnly: true))
        let report = await engine.losslessUpgrade([item.track.id])
        XCTAssertEqual(report.blocked, .cellularBlocked)
        XCTAssertTrue(report.upgraded.isEmpty)
        let started = await transport.started
        XCTAssertTrue(started.isEmpty)
    }

    func testDestinationExistsRefusesOverwriteAndKeepsOriginal() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let files = FakeDownloadFiles()
        await files.put(Data("existing".utf8), at: "Download/Music/歌手 - 歌1.flac")
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, audio: luLosslessAudio(),
                              files: files, transport: transport)
        let report = await engine.losslessUpgrade([item.track.id])
        XCTAssertEqual(report.failed.count, 1)
        XCTAssertEqual(report.failed.first?.failure,
                       .unknown("lossless-upgrade-destination-exists"))
        let started = await transport.started
        XCTAssertTrue(started.isEmpty)
        let applied = await applier.applied
        XCTAssertTrue(applied.isEmpty)
        let existing = await files.data(at: "Download/Music/歌手 - 歌1.flac")
        XCTAssertEqual(existing, Data("existing".utf8))
    }

    func testVerificationFailureRemovesNewFileAndKeepsOriginal() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let files = FakeDownloadFiles()
        await files.put(Data("old-mp3".utf8), at: item.localPath ?? "")
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, audio: luLosslessAudio(),
                              files: files, transport: transport)
        let task = Task { await engine.losslessUpgrade([item.track.id]) }
        await luWait { await transport.started.count == 1 }
        let transfer = await transport.started[0]
        await files.put(Data("<html>not audio</html>".utf8), at: transfer.destinationPath)
        await transport.emit(.completed(transfer.id, path: transfer.destinationPath, bytes: 20))
        let report = await task.value
        XCTAssertEqual(report.failed.count, 1)
        XCTAssertTrue(report.upgraded.isEmpty)
        let newExists = await files.exists(at: transfer.destinationPath)
        XCTAssertFalse(newExists)
        let oldExists = await files.exists(at: item.localPath ?? "")
        XCTAssertTrue(oldExists)
        let applied = await applier.applied
        XCTAssertTrue(applied.isEmpty)
    }

    func testApplyFailureRemovesNewFileAndKeepsOriginal() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item], applyResult: false)
        let files = FakeDownloadFiles()
        await files.put(Data("old-mp3".utf8), at: item.localPath ?? "")
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, audio: luLosslessAudio(),
                              files: files, transport: transport)
        let task = Task { await engine.losslessUpgrade([item.track.id]) }
        await luWait { await transport.started.count == 1 }
        let transfer = await transport.started[0]
        await files.put(luFlacBytes(), at: transfer.destinationPath)
        await transport.emit(.completed(transfer.id, path: transfer.destinationPath,
                                        bytes: 400_000))
        let report = await task.value
        XCTAssertEqual(report.failed.count, 1)
        let newExists = await files.exists(at: transfer.destinationPath)
        XCTAssertFalse(newExists)
        let oldExists = await files.exists(at: item.localPath ?? "")
        XCTAssertTrue(oldExists)
    }

    func testStopCancelsTransferAndNeverApplies() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let files = FakeDownloadFiles()
        let transport = FakeDownloadTransport()
        let engine = luEngine(applier: applier, audio: luLosslessAudio(),
                              files: files, transport: transport)
        let task = Task { await engine.losslessUpgrade([item.track.id]) }
        await luWait { await transport.started.count == 1 }
        let transfer = await transport.started[0]
        await engine.stopLosslessUpgrade()
        await files.put(Data("partial".utf8), at: transfer.destinationPath)
        await transport.emit(.failed(transfer.id, .cancelled))
        let report = await task.value
        XCTAssertTrue(report.stopped)
        XCTAssertTrue(report.upgraded.isEmpty)
        let cancelled = await transport.cancelled
        XCTAssertEqual(cancelled, [transfer.id])
        let partial = await files.exists(at: transfer.destinationPath)
        XCTAssertFalse(partial)
        let applied = await applier.applied
        XCTAssertTrue(applied.isEmpty)
    }

    func testProgressStreamReportsFinishedAndTotal() async {
        let item = luItem(1)
        let applier = LUApplier(items: [item])
        let engine = luEngine(applier: applier, failure: .noSource)
        let stream = await engine.losslessUpgradeProgress()
        let collector = Task { () -> [LosslessUpgradeProgress] in
            var seen: [LosslessUpgradeProgress] = []
            for await next in stream { seen.append(next) }
            return seen
        }
        _ = await engine.losslessUpgrade([item.track.id])
        let cancel = Task {
            try? await Task.sleep(nanoseconds: 50_000_000)
            collector.cancel()
        }
        let seen = await collector.value
        cancel.cancel()
        XCTAssertTrue(seen.contains { $0.finished == 0 && $0.total == 1 })
        XCTAssertTrue(seen.contains { $0.finished == 1 && $0.total == 1 })
    }

    // MARK: - DownloadEngine 的记录交换

    func testDownloadEngineAppliesReplacementAndDeletesOldFileAfterPersist() async {
        let item = luItem(1)
        let stream = FakeQualityStream(failure: .noSource)
        let transport = FakeDownloadTransport()
        let files = FakeDownloadFiles()
        let store = MemoryDownloadFileStore()
        let records = DownloadRecordStore(files: store, diagnostics: FakeLyricsDiagnostics())
        await records.save([item])
        await files.put(Data("old".utf8), at: "Download/Music/歌手 - 歌1.mp3")
        await files.put(luFlacBytes(), at: "Download/Music/歌手 - 歌1.flac")
        let engine = DownloadEngine(streams: stream, transport: transport, files: files,
                                    records: records, network: FakeDownloadNetwork(),
                                    settings: FakeDownloadSettings(),
                                    notifier: FakeDownloadNotifier(),
                                    diagnostics: FakeLyricsDiagnostics())
        await engine.start()
        let replacement = LosslessUpgradeReplacement(
            trackID: item.track.id, fileName: "歌手 - 歌1.flac",
            localPath: "Download/Music/歌手 - 歌1.flac", receivedBytes: 400_000,
            expectedBytes: 400_000, container: .flac, backend: BackendID("test-backend"))
        let applied = await engine.applyLosslessUpgrade(replacement)
        XCTAssertTrue(applied)
        let items = await engine.items()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.fileName, "歌手 - 歌1.flac")
        XCTAssertEqual(items.first?.localPath, "Download/Music/歌手 - 歌1.flac")
        XCTAssertEqual(items.first?.container, .flac)
        XCTAssertEqual(items.first?.requestedQuality, .lossless)
        XCTAssertEqual(items.first?.actualQuality, .lossless)
        XCTAssertEqual(items.first?.origin, .network)
        XCTAssertEqual(items.first?.progress.receivedBytes, 400_000)
        XCTAssertNil(items.first?.fileFacts)
        let oldExists = await files.exists(at: "Download/Music/歌手 - 歌1.mp3")
        XCTAssertFalse(oldExists)
        let newExists = await files.exists(at: "Download/Music/歌手 - 歌1.flac")
        XCTAssertTrue(newExists)
        let reloaded = await records.load()
        XCTAssertEqual(reloaded.first?.fileName, "歌手 - 歌1.flac")
        XCTAssertEqual(reloaded.first?.actualQuality, .lossless)
    }

    func testDownloadEngineRefusesReplacementForUnknownRecord() async {
        let item = luItem(1)
        let stream = FakeQualityStream(failure: .noSource)
        let records = DownloadRecordStore(files: MemoryDownloadFileStore(),
                                          diagnostics: FakeLyricsDiagnostics())
        let engine = DownloadEngine(streams: stream, transport: FakeDownloadTransport(),
                                    files: FakeDownloadFiles(), records: records,
                                    network: FakeDownloadNetwork(),
                                    settings: FakeDownloadSettings(),
                                    notifier: FakeDownloadNotifier(),
                                    diagnostics: FakeLyricsDiagnostics())
        await engine.start()
        let replacement = LosslessUpgradeReplacement(
            trackID: item.track.id, fileName: "x.flac", localPath: "x.flac",
            receivedBytes: 1, expectedBytes: 1, container: .flac, backend: nil)
        let applied = await engine.applyLosslessUpgrade(replacement)
        XCTAssertFalse(applied)
    }
}
