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
    private var fieldSets: [TagFieldSet] = []
    private var gate: CheckedContinuation<Void, Never>?
    private let gateOnFirst: Bool

    init(gateOnFirst: Bool = false) {
        self.gateOnFirst = gateOnFirst
    }

    var writtenPaths: [String] { paths }
    var writtenFields: [TagFieldSet] { fieldSets }

    func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        paths.append(path)
        fieldSets.append(fields)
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

    func shareTempPath(for requestID: DownloadID, fileName: String) async -> String {
        "/tmp/JZShare/\(requestID.rawValue.uuidString)/\(fileName)"
    }

    func copyIntoShareTemp(from source: URL, to path: String) async -> Bool {
        guard path.hasPrefix("/tmp/JZShare/") else { return false }
        let sourceKey = source.isFileURL ? source.path : source.absoluteString
        guard let data = contents[sourceKey] else { return false }
        contents[path] = data
        return true
    }

    func removeShareTemp(at path: String) async -> Bool {
        guard path.hasPrefix("/tmp/JZShare/") else { return false }
        let existed = contents[path] != nil
        contents[path] = nil
        return existed
    }

    func cleanupShareTemps() async {
        for key in Array(contents.keys) where key.hasPrefix("/tmp/JZShare/") {
            contents[key] = nil
        }
    }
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
    let store: WBFileStore
    let library: LocalLibrary

    init(writer: WBWriter, count: Int = 1, items: [DownloadItem]? = nil,
         tags: WBTags = WBTags(), matching: any MetadataMatching = WBMatching(),
         lyrics: (any LyricsServing)? = nil, cover: (any CoverResolving)? = nil,
         images: (any RemoteImageLoading)? = nil) async {
        let store = WBFileStore()
        let records = WBRecords(items: items ?? (1...count).map(wbItem))
        let files = WBFiles()
        let queue = MetadataCompletionQueue(files: store)
        let library = LocalLibrary(
            source: WBImportSource(), tags: tags, writer: writer, store: store, files: files,
            records: records, queue: queue, duplicates: WBDuplicates(),
            matching: matching, storage: WBStorage(), diagnostics: WBDiagnostics(),
            lyrics: lyrics, coverResolver: cover, images: images
        )
        self.writer = writer
        self.records = records
        self.files = files
        self.store = store
        self.library = library
    }
}

private struct WBLyrics: LyricsServing {
    let document: LyricsDocument
    func lyrics(for song: DisplayedTrack, audioDuration: TimeInterval) async -> LyricsOutcome {
        .loaded(document)
    }
}

private struct WBCover: CoverResolving {
    let url: String
    func cover(for query: CoverQuery) async -> CoverResolution { .remote(url) }
}

private struct WBImages: RemoteImageLoading {
    let data: Data
    func load(urlString: String, maxPixel: Int) async -> ImageLoadResult { .data(data) }
}

private func wbGoodLyrics() -> LyricsDocument {
    LyricsDocument(lines: [
        LyricLine(startMs: 1_000, text: "第一句"),
        LyricLine(startMs: 5_000, text: "第二句"),
        LyricLine(startMs: 9_000, text: "第三句"),
    ], source: .qq)
}

final class WritebackBatchTests: XCTestCase {
    // MARK: - T106 分享临时文件元数据内嵌（唯一 CoverResolver/ImageLoader/TagWritingPort）

    private func shareTrack() -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: "qq", raw: "share-1"), title: "晴天",
                       artists: ["周杰伦"], album: "叶惠美", duration: 60,
                       coverURL: "https://img.example/cover.jpg", platform: .qq)
    }

    func testShareMetadataEmbeddingWritesCoverTitleArtistAlbum() async {
        let writer = WBWriter()
        let cover = Data("jpeg-cover".utf8)
        let harness = await WBHarness(writer: writer, count: 1,
                                      cover: WBCover(url: "https://img.example/cover.jpg"),
                                      images: WBImages(data: cover))
        let outcome = await harness.library.embedShareMetadata(
            for: shareTrack(), filePath: "/tmp/JZShare/request-1/晴天.mp3", container: .mp3)
        XCTAssertEqual(outcome, .written, "只有 .written 才算成功")
        let fields = await writer.writtenFields
        XCTAssertEqual(fields.count, 1)
        XCTAssertEqual(fields.first?.title, "晴天")
        XCTAssertEqual(fields.first?.artist, "周杰伦")
        XCTAssertEqual(fields.first?.album, "叶惠美")
        XCTAssertEqual(fields.first?.coverData, cover)
        let paths = await writer.writtenPaths
        XCTAssertEqual(paths, ["/tmp/JZShare/request-1/晴天.mp3"])
    }

    func testShareMetadataEmbeddingMissingCoverFailsWithoutWriting() async {
        let writer = WBWriter()
        let harness = await WBHarness(writer: writer, count: 1)
        let outcome = await harness.library.embedShareMetadata(
            for: shareTrack(), filePath: "/tmp/JZShare/request-1/晴天.mp3", container: .mp3)
        XCTAssertEqual(outcome, .missingCover)
        let fields = await writer.writtenFields
        XCTAssertTrue(fields.isEmpty, "缺封面不得写文件")
    }

    func testShareMetadataEmbeddingSidecarOnlyContainerFailsWithoutWriting() async {
        let writer = WBWriter()
        let cover = Data("jpeg-cover".utf8)
        let harness = await WBHarness(writer: writer, count: 1,
                                      cover: WBCover(url: "https://img.example/cover.jpg"),
                                      images: WBImages(data: cover))
        let outcome = await harness.library.embedShareMetadata(
            for: shareTrack(), filePath: "/tmp/JZShare/request-1/晴天.wav", container: .wav)
        XCTAssertEqual(outcome, .sidecarOnly)
        let fields = await writer.writtenFields
        XCTAssertTrue(fields.isEmpty, "不能原地写封面的容器不得写旁车冒充成功")
    }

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

    // MARK: - T78 歌词质量闸进写回 / T77·T79 下载自动补全

    func testWritebackSkipsBadLyricsSidecarButKeepsGoodOnes() async throws {
        let harness = await WBHarness(writer: WBWriter(), count: 1)
        let item = wbItem(1)
        let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: "歌手 - 歌1.mp3")
        let bad = (0..<70).map { _ in "[00:01.50]人去眉南边" }.joined(separator: "\n")
        try await harness.store.writeAtomically(Data(bad.utf8), to: path)

        _ = await harness.library.writeback([item.track.id])

        let badFields = await harness.writer.writtenFields
        XCTAssertNil(badFields.first?.lyrics, "一字一行展开的坏词不得写进文件")

        let good = "[00:01.00]第一句\n[00:05.00]第二句\n[00:09.00]第三句"
        try await harness.store.writeAtomically(Data(good.utf8), to: path)
        _ = await harness.library.writeback([item.track.id])
        let goodFields = await harness.writer.writtenFields
        XCTAssertEqual(goodFields.last?.lyrics, good, "正常多行词必须保留并写回")
    }

    func testAutoFillDownloadWritesLyricsCoverAndTags() async {
        let cover = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let harness = await WBHarness(
            writer: WBWriter(), count: 1,
            lyrics: WBLyrics(document: wbGoodLyrics()),
            cover: WBCover(url: "https://example.com/cover.jpg"),
            images: WBImages(data: cover)
        )
        let item = wbItem(1)

        await harness.library.autoFillMetadata(for: item.track.id)

        let fields = await harness.writer.writtenFields
        XCTAssertEqual(fields.count, 1, "下载完成应自动写回一次")
        XCTAssertEqual(fields.first?.title, "歌1")
        XCTAssertEqual(fields.first?.artist, "歌手")
        XCTAssertEqual(fields.first?.album, "专辑")
        XCTAssertEqual(fields.first?.lyrics,
                       "[00:01.00]第一句\n[00:05.00]第二句\n[00:09.00]第三句")
        XCTAssertEqual(fields.first?.coverData, cover)
        let expectedCover = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: "歌手 - 歌1.mp3")
        let expectedLyrics = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: "歌手 - 歌1.mp3")
        let hasCover = await harness.files.exists(at: expectedCover)
        let hasLyrics = await harness.files.exists(at: expectedLyrics)
        XCTAssertTrue(hasCover)
        XCTAssertTrue(hasLyrics)
        let stored = await harness.records.item(for: item.track.id)
        XCTAssertEqual(stored?.track.coverURL, expectedCover, "记录封面指向本地旁车，离线可见")
    }

    func testAutoFillRejectsBadLyricsAndStillWritesCover() async {
        let cover = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let badDocument = LyricsDocument(
            lines: (0..<70).map { LyricLine(startMs: 1_500 + $0 * 100, text: "人去眉南边") },
            source: .local)
        let harness = await WBHarness(
            writer: WBWriter(), count: 1,
            lyrics: WBLyrics(document: badDocument),
            cover: WBCover(url: "https://example.com/cover.jpg"),
            images: WBImages(data: cover)
        )
        let item = wbItem(1)

        await harness.library.autoFillMetadata(for: item.track.id)

        let fields = await harness.writer.writtenFields
        XCTAssertEqual(fields.count, 1)
        XCTAssertNil(fields.first?.lyrics, "坏词宁缺勿错，不得写进文件/标签")
        XCTAssertEqual(fields.first?.coverData, cover, "歌词被拒不应拦住封面/歌手/专辑")
    }

    func testBackfillOnlyTouchesItemsMissingMetadata() async {
        let harness = await WBHarness(
            writer: WBWriter(), count: 1,
            items: {
                var complete = wbItem(2)
                complete.fileFacts = LocalFileFacts(
                    title: "歌2", artist: "歌手", album: "专辑",
                    lyrics: "[00:01.00]第一句\n[00:05.00]第二句\n[00:09.00]第三句",
                    duration: 3, hasCover: true, container: .mp3)
                return [wbItem(1), complete]
            }(),
            lyrics: WBLyrics(document: wbGoodLyrics()),
            cover: WBCover(url: "https://example.com/cover.jpg"),
            images: WBImages(data: Data([0xFF, 0xD8, 0xFF, 0xD9]))
        )

        await harness.library.autoFillMissingMetadata()

        let paths = await harness.writer.writtenPaths
        XCTAssertEqual(paths.count, 1, "已有好词/好封面的文件不应被重写")
        XCTAssertEqual(paths.first, "/tmp/wb/" + (wbItem(1).localPath ?? ""))
    }
}
