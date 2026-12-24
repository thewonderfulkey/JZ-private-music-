import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 批量写回测试假件（只测 Domain 编排：进度 / 停止 / 已完成保留）

private actor WBFileStore: FileStore {
    private var storage: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        storage[path] = nil
    }
}

private actor WBTags: TagReadingPort {
    private let stored: LocalFileFacts

    init(title: String = "歌", artist: String = "歌手", album: String = "专辑",
         duration: TimeInterval = 3) {
        stored = LocalFileFacts(title: title, artist: artist, album: album, duration: duration,
                                hasCover: false, container: .mp3)
    }

    func facts(atPath path: String) async -> LocalFileFacts? { stored }

    func coverData(atPath path: String) async -> Data? { nil }
}

/// 可卡住的写标签端口：证明「停止后不再开始下一首，已完成项保留」。
private actor WBWriter: TagWritingPort {
    private var paths: [String] = []
    private var gate: CheckedContinuation<Void, Never>?
    private let gateOnFirst: Bool

    init(gateOnFirst: Bool = false) {
        self.gateOnFirst = gateOnFirst
    }

    var writtenPaths: [String] { paths }

    func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        paths.append(path)
        if gateOnFirst, paths.count == 1 {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                gate = continuation
            }
        }
        return .written
    }

    func readBack(atPath path: String) async -> LocalFileFacts? { nil }

    func waitForGate() async {
        while gate == nil {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    func releaseGate() {
        gate?.resume()
        gate = nil
    }
}

private actor WBRecords: LocalRecordWriting {
    private var items: [DownloadItem]

    init(items: [DownloadItem]) {
        self.items = items
    }

    func records() async -> [DownloadItem] { items }

    func record(for id: TrackID) async -> DownloadItem? {
        items.first { $0.track.id == id }
    }

    func insertImported(_ drafts: [ImportedRecordDraft]) async -> [DownloadID] { [] }

    func updateTrack(_ id: TrackID, track: DisplayedTrack) async {
        guard let index = items.firstIndex(where: { $0.track.id == id }) else { return }
        items[index].track = track
    }

    func updateLocalState(_ id: TrackID, meta: TrackMeta?, facts: LocalFileFacts?) async {
        guard let index = items.firstIndex(where: { $0.track.id == id }) else { return }
        if let meta { items[index].trackMeta = meta }
        if let facts { items[index].fileFacts = facts }
    }

    func item(for id: TrackID) -> DownloadItem? {
        items.first { $0.track.id == id }
    }
}

private actor WBFiles: ImportFilePorting {
    private var contents: [String: Data] = [:]

    func destinationPath(for fileName: String) async -> String {
        DownloadPolicies.musicDirectory + "/" + fileName
    }

    func adopt(tempURL: URL, path: String) async throws(AppFailure) -> String { path }

    func commitNew(tempURL: URL, path: String) async throws(AppFailure) -> String {
        if contents[path] != nil { throw AppFailure.unknown("destination-exists") }
        contents[path] = Data("imported".utf8)
        return path
    }

    func read(at path: String) async -> Data? { contents[path] }

    func baseDirectoryURL() async -> URL { URL(fileURLWithPath: "/tmp/wb", isDirectory: true) }

    func write(_ data: Data, path: String) async throws(AppFailure) -> String {
        contents[path] = data
        return path
    }

    func exists(at path: String) async -> Bool { contents[path] != nil }

    func size(at path: String) async -> Int64? { contents[path].map { Int64($0.count) } }

    func head(at path: String, bytes: Int) async -> [UInt8] { [] }

    func remove(at path: String) async { contents[path] = nil }

    func url(for path: String) async -> URL? {
        URL(fileURLWithPath: "/tmp/wb/" + path)
    }

    func saveLocation() async -> DownloadSaveLocation {
        DownloadSaveLocation(displayName: "下载", path: DownloadPolicies.musicDirectory, isDefault: true)
    }

    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        await saveLocation()
    }

    func resetSaveLocation() async {}
}

private actor WBImportSource: LocalImportSourceing {
    func appFolderAudioFiles(extraDirectory: URL?) async -> [LocalImportCandidate] { [] }
    func existingLibraryFileNames(extraDirectory: URL?) async -> Set<String> { [] }
    func acquire(_ urls: [URL],
                 onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                 isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        ImportAcquireResult()
    }
    func discardStaged(_ acquired: AcquiredFile) async {}
    func clearStagingArea() async {}
}

private actor WBDuplicates: LocalDuplicateJudging {
    func duplicateID(for track: DisplayedTrack, in records: [DownloadItem]) async -> DownloadID? { nil }
}

private struct WBMatching: MetadataMatching {
    func match(for facts: LocalFileFacts) async -> DisplayedTrack? { nil }
}

/// 记录自动匹配收到的查询 facts，并按需返回固定匹配结果。
private actor WBRecordingMatching: MetadataMatching {
    private var queries: [LocalFileFacts] = []
    private let result: DisplayedTrack?

    init(result: DisplayedTrack? = nil) {
        self.result = result
    }

    var receivedFacts: [LocalFileFacts] { queries }

    func match(for facts: LocalFileFacts) async -> DisplayedTrack? {
        queries.append(facts)
        return result
    }
}

private actor WBStorage: LocalStorageAuditing {
    func entries() async -> [LocalFileEntry] { [] }
    func directoryBytes() async -> [String: Int64] { [:] }
    func remove(relativePaths: [String]) async {}
    func ensureDirectory(_ relativePath: String) async {}
}

private final class WBDiagnostics: DiagnosticsPort, @unchecked Sendable {
    func record(_ event: String, level: DiagnosticLevel) {}
}

private func wbItem(_ index: Int) -> DownloadItem {
    let name = "歌手 - 歌\(index).mp3"
    let track = DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue, raw: name),
                               title: "歌\(index)", artists: ["歌手"], album: "专辑",
                               duration: 3, coverURL: nil, platform: .local)
    return DownloadItem(track: track, requestedQuality: .standard, container: .mp3,
                        status: .completed, fileName: name,
                        localPath: DownloadPolicies.musicDirectory + "/" + name, origin: .localFile)
}

private final class WBHarness {
    let writer: WBWriter
    let records: WBRecords
    let files: WBFiles
    let library: LocalLibrary

    init(writer: WBWriter, count: Int = 1, items: [DownloadItem]? = nil,
         tags: WBTags = WBTags(), matching: any MetadataMatching = WBMatching()) async {
        let store = WBFileStore()
        let records = WBRecords(items: items ?? (1...count).map(wbItem))
        let files = WBFiles()
        let queue = MetadataCompletionQueue(files: store)
        let library = LocalLibrary(
            source: WBImportSource(), tags: tags, writer: writer, store: store, files: files,
            records: records, queue: queue, duplicates: WBDuplicates(),
            matching: matching, storage: WBStorage(), diagnostics: WBDiagnostics()
        )
        self.writer = writer
        self.records = records
        self.files = files
        self.library = library
    }
}

final class WritebackBatchTests: XCTestCase {
    func testBatchWritebackWritesEveryTargetAndReportsCounts() async {
        let harness = await WBHarness(writer: WBWriter(), count: 3)
        let ids = (1...3).map(wbItem).map(\.track.id)

        let report = await harness.library.writeback(ids)

        XCTAssertEqual(report.written, ids)
        XCTAssertEqual(report.failed.count, 0)
        let paths = await harness.writer.writtenPaths
        XCTAssertEqual(paths.count, 3)
        XCTAssertEqual(report.summary, "写入 3 首")
    }

    func testStopKeepsCompletedItemsAndDoesNotStartRemaining() async {
        let writer = WBWriter(gateOnFirst: true)
        let harness = await WBHarness(writer: writer, count: 3)
        let items = (1...3).map(wbItem)
        let ids = items.map(\.track.id)

        let task = Task { await harness.library.writeback(ids) }
        await writer.waitForGate()
        await harness.library.stopWriteback()
        await writer.releaseGate()
        let report = await task.value

        XCTAssertEqual(report.written, [ids[0]], "停止后已完成的第 1 首要保留，第 2/3 首不应开始写")
        let paths = await writer.writtenPaths
        XCTAssertEqual(paths.count, 1)
        XCTAssertEqual(paths.first, items[0].localPath.map { "/tmp/wb/" + $0 })
    }

    // MARK: - 编辑不伪造封面旁车（真机 D 轮发现：只改歌名导致封面记录值变 has）

    func testManualEditWithoutNewCoverDoesNotFabricateCoverURL() async {
        let harness = await WBHarness(writer: WBWriter(), count: 1)
        let item = wbItem(1)
        XCTAssertNil(item.track.coverURL)

        _ = await harness.library.editMetadata(for: item.track.id, title: "新歌名",
                                                artist: "歌手", album: "专辑",
                                                lyrics: nil, cover: nil)

        let stored = await harness.records.item(for: item.track.id)
        XCTAssertEqual(stored?.track.title, "新歌名")
        XCTAssertNil(stored?.track.coverURL, "没写新封面却落旁车路径，会让对齐把封面判成缺失")
        XCTAssertEqual(stored?.trackMeta?.locked, ["title"], "改过的字段自动锁定")
    }

    func testManualEditWithNewCoverWritesSidecarAndSetsCoverURL() async throws {
        let harness = await WBHarness(writer: WBWriter(), count: 1)
        let item = wbItem(1)
        let cover = Data([0xFF, 0xD8, 0xFF, 0xD9])

        _ = await harness.library.editMetadata(for: item.track.id, title: "歌1",
                                                artist: "歌手", album: "专辑",
                                                lyrics: nil, cover: cover)

        let stored = await harness.records.item(for: item.track.id)
        let expectedCover = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: "歌手 - 歌1.mp3")
        XCTAssertEqual(stored?.track.coverURL, expectedCover)
        let exists = await harness.files.exists(at: expectedCover)
        XCTAssertTrue(exists, "写了新封面但旁车文件不存在")
    }

    // MARK: - 保存后自动匹配（改后的记录值查询；锁定字段不被覆盖）

    private func wbMatchedTrack() -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.netease.rawValue, raw: "match-1"),
                       title: "匹配歌名", artists: ["匹配歌手"], album: "匹配专辑",
                       duration: 200, coverURL: "https://example.com/cover.jpg",
                       platform: .netease)
    }

    func testManualEditAutomaticallyMatchesMissingFieldsWithChangedRecordValues() async {
        let matching = WBRecordingMatching(result: wbMatchedTrack())
        let tags = WBTags(title: "文件歌名", artist: "文件歌手", album: "文件专辑", duration: 4)
        let harness = await WBHarness(writer: WBWriter(), count: 1, tags: tags, matching: matching)
        let item = wbItem(1)

        let report = await harness.library.editMetadata(for: item.track.id, title: "改后的歌名",
                                                        artist: "歌手", album: "专辑",
                                                        lyrics: nil, cover: nil)

        let stored = await harness.records.item(for: item.track.id)
        XCTAssertEqual(stored?.track.title, "改后的歌名", "手填并锁定的歌名不得被自动匹配覆盖")
        XCTAssertEqual(stored?.track.artists, ["匹配歌手"], "未锁的歌手应被自动匹配补全")
        XCTAssertEqual(stored?.track.album, "匹配专辑", "未锁的专辑应被自动匹配补全")
        XCTAssertEqual(stored?.track.coverURL, "https://example.com/cover.jpg", "未锁的封面应被自动匹配补全")
        XCTAssertEqual(stored?.track.duration, 200, "未锁的时长应被自动匹配补全")
        XCTAssertEqual(stored?.trackMeta?.locked, ["title"])
        XCTAssertEqual(stored?.trackMeta?.matchedPlatform, MusicPlatform.netease.rawValue)
        XCTAssertEqual(stored?.trackMeta?.matchedID, "match-1")
        XCTAssertEqual(stored?.trackMeta?.source, "auto-matched")
        XCTAssertNotNil(report, "保存后应返回自动匹配后的对齐报告")

        let queries = await matching.receivedFacts
        XCTAssertEqual(queries.count, 1, "保存后必须自动执行一次匹配")
        XCTAssertEqual(queries.first?.title, "改后的歌名", "查询必须用改后的记录值，不是文件旧标签")
        XCTAssertEqual(queries.first?.artist, "歌手", "歌手查询用记录值，不是文件旧歌手")
        XCTAssertEqual(queries.first?.album, "专辑", "专辑查询用记录值，不是文件旧专辑")
        XCTAssertEqual(queries.first?.duration, 3, "时长查询用记录值，不是文件旧时长")
    }

    func testManualEditLocksManuallyChangedArtistAgainstAutoMatch() async {
        let matching = WBRecordingMatching(result: wbMatchedTrack())
        let tags = WBTags(title: "文件歌名", artist: "文件歌手", album: "文件专辑", duration: 4)
        let harness = await WBHarness(writer: WBWriter(), count: 1, tags: tags, matching: matching)
        let item = wbItem(1)

        _ = await harness.library.editMetadata(for: item.track.id, title: "改后的歌名",
                                                artist: "手填歌手", album: "专辑",
                                                lyrics: nil, cover: nil)

        let stored = await harness.records.item(for: item.track.id)
        XCTAssertEqual(stored?.track.title, "改后的歌名")
        XCTAssertEqual(stored?.track.artists, ["手填歌手"], "手填并锁定的歌手不得被自动匹配覆盖")
        XCTAssertEqual(stored?.track.album, "匹配专辑", "未锁字段仍应自动补全")
        XCTAssertEqual(stored?.track.coverURL, "https://example.com/cover.jpg")
        XCTAssertEqual(Set(stored?.trackMeta?.locked ?? []), Set(["title", "artist"]))

        let query = await matching.receivedFacts.first
        XCTAssertEqual(query?.title, "改后的歌名")
        XCTAssertEqual(query?.artist, "手填歌手", "匹配查询必须用改后的歌手记录值")
    }

    func testRematchQueriesCurrentRecordValuesInsteadOfFileTags() async {
        let matching = WBRecordingMatching(result: nil)
        let tags = WBTags(title: "文件歌名", artist: "文件歌手", album: "文件专辑", duration: 9)
        let harness = await WBHarness(writer: WBWriter(), count: 1, tags: tags, matching: matching)
        let item = wbItem(1)

        let report = await harness.library.rematch(for: item.track.id)

        XCTAssertNotNil(report, "无匹配时仍应返回当前对齐报告")
        let query = await matching.receivedFacts.first
        XCTAssertEqual(query?.title, "歌1", "手动重新匹配也必须用记录当前值")
        XCTAssertEqual(query?.artist, "歌手")
        XCTAssertEqual(query?.album, "专辑")
        XCTAssertEqual(query?.duration, 3)
        let stored = await harness.records.item(for: item.track.id)
        XCTAssertEqual(stored?.track.title, "歌1")
    }
}
