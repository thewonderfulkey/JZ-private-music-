import Foundation
import XCTest
import JZCore
import JZDomain

// MARK: - 假件

/// 导入源：记录 stage/discard/clear，可让某个文件 stage 失败。
private actor ImportFakeSource: LocalImportSourceing {
    private var staging: [String: StagedImport] = [:]
    private var failingStageNames: Set<String> = []
    private var stagedBytes: [String: Int64] = [:]
    private var candidateList: [LocalImportCandidate] = []
    private(set) var stageCalls: [URL] = []
    private(set) var discarded: [StagedImport] = []
    private(set) var clearCalls = 0

    var stagedCount: Int { staging.count }

    func setFailingStage(_ fileName: String) {
        failingStageNames.insert(fileName)
    }

    func setStagedBytes(_ bytes: Int64, forFile fileName: String) {
        stagedBytes[fileName] = bytes
    }

    func setCandidates(_ candidates: [LocalImportCandidate]) {
        candidateList = candidates
    }

    func appFolderAudioFiles() async -> [LocalImportCandidate] {
        candidateList
    }

    func stage(_ url: URL) async throws(AppFailure) -> StagedImport {
        stageCalls.append(url)
        let fileName = url.lastPathComponent
        if failingStageNames.contains(fileName) {
            throw AppFailure.fileMissing
        }
        let container = LocalLibraryPolicies.Import.container(forFileName: fileName) ?? .unknown
        let staged = StagedImport(url: URL(fileURLWithPath: "/tmp/ImportStaging/\(UUID().uuidString)/\(fileName)"),
                                  fileName: fileName,
                                  bytes: stagedBytes[fileName] ?? 1_024,
                                  container: container)
        staging[staged.url.path] = staged
        return staged
    }

    func discardStaged(_ staged: StagedImport) async {
        discarded.append(staged)
        staging[staged.url.path] = nil
    }

    func clearStagingArea() async {
        clearCalls += 1
        staging.removeAll()
    }
}

/// 读标签：按文件名给预设 facts；`setUnreadable` 让读标返回 nil。
private actor ImportFakeTags: TagReadingPort {
    private var factsByFile: [String: LocalFileFacts] = [:]
    private var unreadableFiles: Set<String> = []
    private var covers: [String: Data] = [:]
    private(set) var readPaths: [String] = []

    func setFacts(_ facts: LocalFileFacts, forFile fileName: String) {
        factsByFile[fileName] = facts
    }

    func setUnreadable(_ fileName: String) {
        unreadableFiles.insert(fileName)
    }

    func setCover(_ data: Data, forFile fileName: String) {
        covers[fileName] = data
    }

    func facts(atPath path: String) async -> LocalFileFacts? {
        let fileName = (path as NSString).lastPathComponent
        readPaths.append(path)
        if unreadableFiles.contains(fileName) { return nil }
        return factsByFile[fileName]
    }

    func coverData(atPath path: String) async -> Data? {
        covers[(path as NSString).lastPathComponent]
    }
}

/// 文件端口：内存文件表；记录 adopt / remove / write，可挂 adopt 钩子（取消用）。
private actor ImportFakeFiles: DownloadFilePort {
    private var sourceFiles: [String: Int64] = [:]
    private var contents: [String: Data] = [:]
    private var adoptHook: (@Sendable (Int) async -> Void)?
    private(set) var adoptedPaths: [String] = []
    private(set) var removedPaths: [String] = []
    private(set) var writtenPaths: [String] = []
    private(set) var writtenData: [String: Data] = [:]
    private var location = DownloadSaveLocation(displayName: "下载",
                                                path: "Download/Music", isDefault: true)

    func addSource(_ url: URL, bytes: Int64) {
        sourceFiles[url.path] = bytes
    }

    func setOnAdopt(_ hook: @escaping @Sendable (Int) async -> Void) {
        adoptHook = hook
    }

    func contentPaths() -> Set<String> {
        Set(contents.keys)
    }

    func hasFile(_ path: String) -> Bool {
        contents[path] != nil
    }

    func destinationPath(for fileName: String) async -> String {
        "\(location.path)/\(fileName)"
    }

    func adopt(tempURL: URL, path: String) async throws(AppFailure) -> String {
        contents[path] = Data("adopted".utf8)
        adoptedPaths.append(path)
        if let adoptHook {
            await adoptHook(adoptedPaths.count)
        }
        return path
    }

    func write(_ data: Data, path: String) async throws(AppFailure) -> String {
        contents[path] = data
        writtenPaths.append(path)
        writtenData[path] = data
        return path
    }

    func exists(at path: String) async -> Bool {
        sourceFiles[path] != nil || contents[path] != nil
    }

    func size(at path: String) async -> Int64? {
        if let bytes = sourceFiles[path] { return bytes }
        return contents[path].map { Int64($0.count) }
    }

    func head(at path: String, bytes: Int) async -> [UInt8] {
        guard let data = contents[path] else { return [] }
        return [UInt8](data.prefix(bytes))
    }

    func remove(at path: String) async {
        removedPaths.append(path)
        contents[path] = nil
    }

    func url(for path: String) async -> URL? {
        contents[path] == nil ? nil : URL(fileURLWithPath: "/tmp/\(path)")
    }

    func saveLocation() async -> DownloadSaveLocation {
        location
    }

    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        location = DownloadSaveLocation(displayName: url.lastPathComponent,
                                        path: url.path, isDefault: false)
        return location
    }

    func resetSaveLocation() async {
        location = DownloadSaveLocation(displayName: "下载",
                                        path: "Download/Music", isDefault: true)
    }
}

/// 记录写口：内存列表；`setInsertFailure(true)` 时批量插入返回空（模拟进记录失败）。
private actor ImportFakeRecords: LocalRecordWriting {
    private(set) var items: [DownloadItem] = []
    private var insertFails = false
    private(set) var insertBatches: [[ImportedRecordDraft]] = []

    func setInsertFailure(_ value: Bool) {
        insertFails = value
    }

    func seed(_ item: DownloadItem) {
        items.append(item)
    }

    func records() async -> [DownloadItem] {
        items
    }

    func record(for id: TrackID) async -> DownloadItem? {
        items.first { $0.track.id == id }
    }

    func insertImported(_ drafts: [ImportedRecordDraft]) async -> [DownloadID] {
        insertBatches.append(drafts)
        guard !insertFails else { return [] }
        var ids: [DownloadID] = []
        for draft in drafts {
            let id = DownloadID()
            ids.append(id)
            items.append(DownloadItem(id: id, track: draft.track,
                                      requestedQuality: .standard,
                                      container: draft.container,
                                      status: .completed,
                                      progress: DownloadProgress(receivedBytes: draft.bytes,
                                                                 expectedBytes: draft.bytes),
                                      fileName: draft.fileName,
                                      localPath: draft.localPath,
                                      origin: .localFile,
                                      trackMeta: draft.meta,
                                      fileFacts: draft.facts))
        }
        return ids
    }

    func updateTrack(_ id: TrackID, track: DisplayedTrack) async {}

    func updateLocalState(_ id: TrackID, meta: TrackMeta?, facts: LocalFileFacts?) async {}
}

private actor ImportFakeCompletion: CompletionQueueing {
    private(set) var batches: [[TrackID]] = []

    func enqueue(_ trackIDs: [TrackID]) async {
        batches.append(trackIDs)
    }

    var enqueued: [TrackID] { batches.flatMap { $0 } }
}

/// 去重判定：只有显式配置过的歌名才判重（返回非 nil = 同一首），其余一律不重复。
private actor ImportFakeDuplicates: LocalDuplicateJudging {
    private var duplicateTitles: Set<String> = []
    private(set) var askedCount = 0

    func markDuplicate(title: String) {
        duplicateTitles.insert(title)
    }

    func duplicateID(for track: DisplayedTrack, in records: [DownloadItem]) async -> DownloadID? {
        askedCount += 1
        guard duplicateTitles.contains(track.title) else { return nil }
        return records.first?.id ?? DownloadID()
    }
}

private final class ImportFakeDiagnostics: DiagnosticsPort, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(event)
    }

    var events: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private final class ImportTestHarness {
    let source: ImportFakeSource
    let tags: ImportFakeTags
    let files: ImportFakeFiles
    let records: ImportFakeRecords
    let completion: ImportFakeCompletion
    let duplicates: ImportFakeDuplicates
    let diagnostics: ImportFakeDiagnostics
    let engine: ImportEngine

    init() {
        let source = ImportFakeSource()
        let tags = ImportFakeTags()
        let files = ImportFakeFiles()
        let records = ImportFakeRecords()
        let completion = ImportFakeCompletion()
        let duplicates = ImportFakeDuplicates()
        let diagnostics = ImportFakeDiagnostics()
        self.source = source
        self.tags = tags
        self.files = files
        self.records = records
        self.completion = completion
        self.duplicates = duplicates
        self.diagnostics = diagnostics
        self.engine = ImportEngine(source: source, tags: tags, files: files,
                                   records: records, completion: completion,
                                   duplicates: duplicates, diagnostics: diagnostics)
    }
}

private func importURL(_ fileName: String, folder: String = "imports") -> URL {
    URL(fileURLWithPath: "/\(folder)/\(fileName)")
}

private func importFacts(title: String, artist: String = "周杰伦", album: String = "叶惠美",
                         duration: TimeInterval = 200, hasCover: Bool = false,
                         container: AudioContainer = .mp3) -> LocalFileFacts {
    LocalFileFacts(title: title, artist: artist, album: album, duration: duration,
                   hasCover: hasCover, container: container)
}

// MARK: - 测试

final class ImportEngineTests: XCTestCase {
    /// 1. 成功导入 3 个：报告 3 条、列表新增 3、进度 1/3→2/3→3/3、暂存空。
    func testImportsThreeFilesWithProgressAndCleanStaging() async throws {
        let world = ImportTestHarness()
        let urls = ["a1.mp3", "a2.mp3", "a3.mp3"].map { importURL($0) }
        for (index, url) in urls.enumerated() {
            await world.files.addSource(url, bytes: Int64(1_000 + index))
            await world.tags.setFacts(importFacts(title: "歌\(index + 1)"),
                                      forFile: url.lastPathComponent)
        }

        let stream = await world.engine.progress()
        let progressTask = Task { () -> [ImportProgress] in
            var collected: [ImportProgress] = []
            for await progress in stream {
                collected.append(progress)
                if collected.count == 3 { break }
            }
            return collected
        }
        let report = await world.engine.importFiles(urls)
        let progress = await progressTask.value

        XCTAssertEqual(report.importedCount, 3)
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertTrue(report.duplicates.isEmpty)
        XCTAssertFalse(report.cancelled)
        XCTAssertEqual(progress.map(\.finished), [1, 2, 3])
        XCTAssertEqual(progress.map(\.total), [3, 3, 3])
        XCTAssertEqual(progress.map(\.currentFileName), ["a1.mp3", "a2.mp3", "a3.mp3"])

        let items = await world.records.items
        XCTAssertEqual(items.count, 3)
        XCTAssertEqual(items.map(\.track.title), ["歌1", "歌2", "歌3"])
        XCTAssertEqual(items.map(\.track.artists), [["周杰伦"], ["周杰伦"], ["周杰伦"]])
        XCTAssertEqual(items.map(\.fileName), ["周杰伦 - 歌1.mp3", "周杰伦 - 歌2.mp3", "周杰伦 - 歌3.mp3"])
        XCTAssertEqual(Set(items.map(\.id)), Set(report.importedIDs))
        let insertBatches = await world.records.insertBatches
        XCTAssertEqual(insertBatches.count, 1)

        let adopted = await world.files.adoptedPaths
        XCTAssertEqual(adopted.count, 3)
        let stagedCount = await world.source.stagedCount
        XCTAssertEqual(stagedCount, 0)
        let clearCalls = await world.source.clearCalls
        XCTAssertEqual(clearCalls, 1)
    }

    /// 1b. App 目录浏览只转发导入源的结果（入口唯一，不另扫目录）。
    func testAppFolderAudioFilesDelegatesToSource() async throws {
        let world = ImportTestHarness()
        let candidate = LocalImportCandidate(url: URL(fileURLWithPath: "/docs/Download/Music/a.mp3"),
                                             fileName: "a.mp3", bytes: 10, container: .mp3)
        await world.source.setCandidates([candidate])

        let candidates = await world.engine.appFolderAudioFiles()

        XCTAssertEqual(candidates, [candidate])
    }

    /// 2. 缺字段：facts 全空 → 记录仍建、标题用文件名、进补全队列。
    func testMissingFieldsStillImportsAndEnqueuesCompletion() async throws {
        let world = ImportTestHarness()
        let url = importURL("song1.mp3")
        await world.files.addSource(url, bytes: 1_000)
        await world.tags.setFacts(LocalFileFacts(), forFile: "song1.mp3")

        let report = await world.engine.importFiles([url])

        XCTAssertEqual(report.importedCount, 1)
        let items = await world.records.items
        let item = try XCTUnwrap(items.first)
        XCTAssertEqual(item.track.title, "song1")
        XCTAssertEqual(item.track.artists, ["未知歌手"])
        XCTAssertEqual(item.track.album, "")
        XCTAssertEqual(item.track.duration, 0)
        XCTAssertEqual(item.track.platform, .local)
        XCTAssertEqual(item.track.id.platform, MusicPlatform.local.rawValue)
        XCTAssertNil(item.track.coverURL)
        XCTAssertTrue(item.fileFacts?.unreadable == false)

        let enqueued = await world.completion.enqueued
        XCTAssertEqual(enqueued, [item.track.id])
        let batches = await world.completion.batches
        XCTAssertEqual(batches.count, 1)
    }

    /// 2b. 读标失败（facts 为 nil）→ 仍导入，标不可读并进补全队列，不丢文件。
    func testUnreadableFactsStillImportsFile() async throws {
        let world = ImportTestHarness()
        let url = importURL("broken-tags.mp3")
        await world.files.addSource(url, bytes: 2_000)
        await world.tags.setUnreadable("broken-tags.mp3")

        let report = await world.engine.importFiles([url])

        XCTAssertEqual(report.importedCount, 1)
        let items = await world.records.items
        let item = try XCTUnwrap(items.first)
        XCTAssertEqual(item.track.title, "broken-tags")
        XCTAssertEqual(item.fileFacts?.unreadable, true)
        let enqueued = await world.completion.enqueued
        XCTAssertEqual(enqueued, [item.track.id])
    }

    /// 3. 不支持扩展名 / 超大 / stage 失败 → 对应 reason，列表不增，暂存不残留。
    func testRejectsUnsupportedTooLargeAndStageFailure() async throws {
        let world = ImportTestHarness()
        let unsupported = importURL("notes.txt")
        let tooLarge = importURL("huge.mp3")
        let broken = importURL("broken.mp3")
        await world.files.addSource(tooLarge, bytes: LocalLibraryPolicies.Import.maxFileBytes + 1)
        await world.files.addSource(broken, bytes: 1_000)
        await world.source.setFailingStage("broken.mp3")

        let report = await world.engine.importFiles([unsupported, tooLarge, broken])

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.failures.map(\.reason), [.unsupportedType, .tooLarge, .storageFailed])
        XCTAssertEqual(report.failures.map(\.fileName), ["notes.txt", "huge.mp3", "broken.mp3"])
        let items = await world.records.items
        XCTAssertTrue(items.isEmpty)
        let adopted = await world.files.adoptedPaths
        XCTAssertTrue(adopted.isEmpty)
        let stagedCount = await world.source.stagedCount
        XCTAssertEqual(stagedCount, 0)
    }

    /// 4. 同一批里重名 → 文件名加序号，两条都进列表。
    func testSameBatchDuplicateNamesGetIndexed() async throws {
        let world = ImportTestHarness()
        let first = importURL("song.mp3", folder: "imports/disc1")
        let second = importURL("song.mp3", folder: "imports/disc2")
        await world.files.addSource(first, bytes: 1_000)
        await world.files.addSource(second, bytes: 1_000)
        await world.tags.setFacts(importFacts(title: "晴天"), forFile: "song.mp3")

        let report = await world.engine.importFiles([first, second])

        XCTAssertEqual(report.importedCount, 2)
        let items = await world.records.items
        XCTAssertEqual(items.map(\.fileName), ["周杰伦 - 晴天.mp3", "周杰伦 - 晴天 2.mp3"])
        let adopted = await world.files.adoptedPaths
        XCTAssertEqual(adopted, ["Download/Music/周杰伦 - 晴天.mp3",
                                 "Download/Music/周杰伦 - 晴天 2.mp3"])
        let remaining = await world.files.contentPaths()
        XCTAssertEqual(remaining.count, 2)
    }

    /// 4b. 两次导入同名不同文件 → 第二次也加序号（跨批次不覆盖前一份）。
    func testSecondImportOfSameNameGetsIndex() async throws {
        let world = ImportTestHarness()
        let first = importURL("song.mp3", folder: "imports/first")
        let second = importURL("song.mp3", folder: "imports/second")
        await world.files.addSource(first, bytes: 1_000)
        await world.files.addSource(second, bytes: 1_000)
        await world.tags.setFacts(importFacts(title: "晴天"), forFile: "song.mp3")

        let firstReport = await world.engine.importFiles([first])
        let secondReport = await world.engine.importFiles([second])

        XCTAssertEqual(firstReport.importedCount, 1)
        XCTAssertEqual(secondReport.importedCount, 1)
        let items = await world.records.items
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.map(\.fileName), ["周杰伦 - 晴天.mp3", "周杰伦 - 晴天 2.mp3"])
        let adopted = await world.files.adoptedPaths
        XCTAssertEqual(adopted.count, 2)
        let remaining = await world.files.contentPaths()
        XCTAssertEqual(remaining.count, 2)
    }

    /// 5. 取消（第 2 个文件落盘时取消）→ cancelled=true、列表只有第 1 条、暂存空、已 adopt 未入库的被删。
    func testCancelOnSecondFileRemovesAdoptedFileAndKeepsFirst() async throws {
        let world = ImportTestHarness()
        let urls = ["a1.mp3", "a2.mp3", "a3.mp3"].map { importURL($0) }
        for (index, url) in urls.enumerated() {
            await world.files.addSource(url, bytes: 1_000)
            await world.tags.setFacts(importFacts(title: "歌\(index + 1)"),
                                      forFile: url.lastPathComponent)
        }
        let engine = world.engine
        await world.files.setOnAdopt { count in
            if count == 2 {
                await engine.cancelImport()
            }
        }

        let report = await world.engine.importFiles(urls)

        XCTAssertTrue(report.cancelled)
        XCTAssertEqual(report.importedCount, 1)
        let items = await world.records.items
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.track.title, "歌1")
        let adopted = await world.files.adoptedPaths
        XCTAssertEqual(adopted.count, 2)
        let removed = await world.files.removedPaths
        XCTAssertEqual(removed, [adopted[1]])
        let remaining = await world.files.contentPaths()
        XCTAssertEqual(remaining, Set([adopted[0]]))
        let stagedCount = await world.source.stagedCount
        XCTAssertEqual(stagedCount, 0)
        let stageCalls = await world.source.stageCalls
        XCTAssertEqual(stageCalls.count, 2)
    }

    /// 6. 批量插入失败 → 报告 storageFailed、列表不增、已 adopt 的文件被删、不补全。
    func testBatchInsertFailureRollsBackAdoptedFiles() async throws {
        let world = ImportTestHarness()
        let urls = ["b1.mp3", "b2.mp3"].map { importURL($0) }
        for (index, url) in urls.enumerated() {
            await world.files.addSource(url, bytes: 1_000)
            await world.tags.setFacts(importFacts(title: "歌\(index + 1)"),
                                      forFile: url.lastPathComponent)
        }
        await world.records.setInsertFailure(true)

        let report = await world.engine.importFiles(urls)

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.failures.map(\.reason), [.storageFailed, .storageFailed])
        let items = await world.records.items
        XCTAssertTrue(items.isEmpty)
        let adopted = await world.files.adoptedPaths
        XCTAssertEqual(adopted.count, 2)
        let removed = await world.files.removedPaths
        XCTAssertEqual(Set(removed), Set(adopted))
        let remaining = await world.files.contentPaths()
        XCTAssertTrue(remaining.isEmpty)
        let enqueued = await world.completion.batches
        XCTAssertTrue(enqueued.isEmpty)
    }

    /// 7. 去重：duplicates 判重 → 跳过、列表不增、report.duplicates 含文件名。
    func testDuplicateIsSkipped() async throws {
        let world = ImportTestHarness()
        let existingTrack = DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue,
                                                       raw: "online-1"),
                                           title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                           duration: 200, coverURL: nil, platform: .qq)
        await world.records.seed(DownloadItem(track: existingTrack,
                                              requestedQuality: .standard,
                                              status: .completed))
        let url = importURL("song.mp3")
        await world.files.addSource(url, bytes: 1_000)
        await world.tags.setFacts(importFacts(title: "晴天"), forFile: "song.mp3")
        await world.duplicates.markDuplicate(title: "晴天")

        let report = await world.engine.importFiles([url])

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.duplicates, ["song.mp3"])
        XCTAssertTrue(report.failures.isEmpty)
        let items = await world.records.items
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.track.id, existingTrack.id)
        let adopted = await world.files.adoptedPaths
        XCTAssertTrue(adopted.isEmpty)
        let stagedCount = await world.source.stagedCount
        XCTAssertEqual(stagedCount, 0)
        let asked = await world.duplicates.askedCount
        XCTAssertEqual(asked, 1)
    }

    /// 8. 封面：存旁车后 track.coverURL 写相对路径；没读到封面字节就不写旁车。
    func testCoverIsWrittenAsSidecar() async throws {
        let world = ImportTestHarness()
        let withCover = importURL("cover.mp3")
        let withoutCoverData = importURL("no-cover-data.mp3")
        await world.files.addSource(withCover, bytes: 1_000)
        await world.files.addSource(withoutCoverData, bytes: 1_000)
        await world.tags.setFacts(importFacts(title: "晴天", hasCover: true), forFile: "cover.mp3")
        await world.tags.setCover(Data("JPEG".utf8), forFile: "cover.mp3")
        await world.tags.setFacts(importFacts(title: "七里香", hasCover: true),
                                  forFile: "no-cover-data.mp3")

        let report = await world.engine.importFiles([withCover, withoutCoverData])

        XCTAssertEqual(report.importedCount, 2)
        let items = await world.records.items
        XCTAssertEqual(items.first?.track.coverURL, "Download/Cover/周杰伦 - 晴天.jpg")
        XCTAssertEqual(items.last?.track.coverURL, nil)
        XCTAssertEqual(items.last?.fileFacts?.hasCover, false)
        let written = await world.files.writtenPaths
        XCTAssertEqual(written, ["Download/Cover/周杰伦 - 晴天.jpg"])
        let writtenData = await world.files.writtenData
        XCTAssertEqual(writtenData["Download/Cover/周杰伦 - 晴天.jpg"], Data("JPEG".utf8))
    }
}
