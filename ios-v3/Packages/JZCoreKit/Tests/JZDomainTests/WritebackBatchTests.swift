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
    func facts(atPath path: String) async -> LocalFileFacts? {
        LocalFileFacts(title: "歌", artist: "歌手", album: "专辑", duration: 3,
                       hasCover: false, container: .mp3)
    }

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

    init(writer: WBWriter, count: Int) async {
        let store = WBFileStore()
        let tags = WBTags()
        let records = WBRecords(items: (1...count).map(wbItem))
        let files = WBFiles()
        let queue = MetadataCompletionQueue(files: store)
        let library = LocalLibrary(
            source: WBImportSource(), tags: tags, writer: writer, store: store, files: files,
            records: records, queue: queue, duplicates: WBDuplicates(),
            matching: WBMatching(), storage: WBStorage(), diagnostics: WBDiagnostics()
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
}
