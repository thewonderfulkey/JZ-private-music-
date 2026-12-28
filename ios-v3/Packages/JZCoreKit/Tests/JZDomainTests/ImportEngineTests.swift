import Foundation
import XCTest
import JZCore
import JZDomain

// MARK: - 假件（M8-6 T4：先抢后解析 / 所有权 / 不覆盖）

/// 目录展开后的逐首结果（fake acquire 的中间计划）。
private enum ImportFakeAcquirePlan {
    case file(AcquiredFile)
    case failure(ImportFailure)
}

/// 导入源：记录 acquire/候选/盘上文件名；stage 全在内存里，不碰磁盘。
private actor ImportFakeSource: LocalImportSourceing {
    private var staged: [URL: AcquiredFile] = [:]
    private var acquireFailures: [URL: ImportFailure] = [:]
    private var folderContents: [URL: [AcquiredFile]] = [:]
    private var candidateList: [LocalImportCandidate] = []
    private var existingNames: Set<String> = []
    private var missedCount = 0
    private var abortedEarly = false

    private(set) var acquireCalls: [[URL]] = []
    private(set) var acquireExtraQueries: [URL?] = []
    private(set) var discarded: [AcquiredFile] = []
    private(set) var clearCalls = 0
    private(set) var appFolderExtraQueries: [URL?] = []
    private(set) var existingNameExtraQueries: [URL?] = []

    func setStaged(_ url: URL, bytes: Int64 = 100,
                   container: AudioContainer? = nil) {
        let name = url.lastPathComponent
        let resolved = container ?? LocalLibraryPolicies.Import.container(forFileName: name) ?? .mp3
        staged[url] = AcquiredFile(url: URL(fileURLWithPath: "/staging/\(name)"),
                                   originalName: name, bytes: bytes, container: resolved,
                                   ownership: .externalStaged, origin: .picker)
    }

    /// 模拟 Platform 的文件夹展开结果：目录 URL → 逐首 AcquiredFile（库内 `.inPlace` / 库外 `.externalStaged`）。
    func setFolder(_ url: URL, files: [AcquiredFile]) {
        folderContents[url] = files
    }

    /// 模拟 LocalImportSourceLive 的目录展开：按唯一格式表只收支持的音频，隐藏/非音频直接忽略。
    func setFolderNames(_ url: URL, names: [String]) {
        var files: [AcquiredFile] = []
        for name in names where !name.hasPrefix(".") {
            let fileName = (name as NSString).lastPathComponent
            guard let container = LocalLibraryPolicies.Import.container(forFileName: fileName) else { continue }
            files.append(AcquiredFile(url: URL(fileURLWithPath: "/staging/\(fileName)"),
                                      originalName: fileName, bytes: 10, container: container,
                                      ownership: .externalStaged, origin: .picker))
        }
        folderContents[url] = files
    }

    func setAcquireFailure(_ url: URL, reason: ImportFailureReason, detail: String? = nil) {
        acquireFailures[url] = ImportFailure(fileName: url.lastPathComponent, reason: reason, detail: detail)
    }

    func setCandidates(_ candidates: [LocalImportCandidate]) {
        candidateList = candidates
    }

    func setExistingNames(_ names: Set<String>) {
        existingNames = names
    }

    func setMissed(_ count: Int, abortedEarly: Bool) {
        missedCount = count
        self.abortedEarly = abortedEarly
    }

    func appFolderAudioFiles(extraDirectory: URL?) async -> [LocalImportCandidate] {
        appFolderExtraQueries.append(extraDirectory)
        return candidateList
    }

    func existingLibraryFileNames(extraDirectory: URL?) async -> Set<String> {
        existingNameExtraQueries.append(extraDirectory)
        return existingNames
    }

    func acquire(_ urls: [URL],
                 extraDirectory: URL?,
                 onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                 isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        acquireExtraQueries.append(extraDirectory)
        return await acquire(urls, onProgress: onProgress, isCancelled: isCancelled)
    }

    func acquire(_ urls: [URL],
                 onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                 isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        acquireCalls.append(urls)
        // 模拟「没抢到/预算到」：不产生逐文件失败（那些属于 missed，不是 storageFailed）。
        if missedCount > 0 {
            await onProgress(ImportProgress(phase: .acquiring, finished: 0,
                                            total: urls.count, currentFileName: nil))
            return ImportAcquireResult(files: [], failures: [],
                                       missedCount: missedCount, abortedEarly: abortedEarly)
        }
        // 展开：目录 URL 用预置的逐首结果（模拟 Platform 递归展开）；文件 URL 按原语义。
        var planned: [(name: String, result: ImportFakeAcquirePlan)] = []
        for url in urls {
            if let files = folderContents[url] {
                for file in files { planned.append((file.originalName, .file(file))) }
            } else if let failure = acquireFailures[url] {
                planned.append((url.lastPathComponent, .failure(failure)))
            } else if let file = staged[url] {
                planned.append((url.lastPathComponent, .file(file)))
            } else {
                planned.append((url.lastPathComponent,
                                .failure(ImportFailure(fileName: url.lastPathComponent,
                                                       reason: .tempExpired,
                                                       detail: "选中的文件已不在原位置"))))
            }
        }
        var files: [AcquiredFile] = []
        var failures: [ImportFailure] = []
        for (index, item) in planned.enumerated() {
            await onProgress(ImportProgress(phase: .acquiring, finished: index,
                                            total: planned.count, currentFileName: item.name))
            switch item.result {
            case .file(let file): files.append(file)
            case .failure(let failure): failures.append(failure)
            }
        }
        await onProgress(ImportProgress(phase: .acquiring, finished: planned.count,
                                        total: planned.count, currentFileName: nil))
        return ImportAcquireResult(files: files, failures: failures,
                                   missedCount: missedCount, abortedEarly: abortedEarly)
    }

    func discardStaged(_ acquired: AcquiredFile) async {
        guard acquired.ownership == .externalStaged else { return }
        discarded.append(acquired)
    }

    func clearStagingArea() async {
        clearCalls += 1
    }
}

/// 读标签：按文件名给预设 facts；可让某文件读标返回 nil、挂 onRead（取消测试用）。
private actor ImportFakeTags: TagReadingPort {
    private var factsByFile: [String: LocalFileFacts] = [:]
    private var unreadableFiles: Set<String> = []
    private var covers: [String: Data] = [:]
    private var onRead: (@Sendable (String) async -> Void)?
    private let events: ImportEventRecorder?
    private(set) var readPaths: [String] = []
    private(set) var coverPaths: [String] = []

    init(events: ImportEventRecorder? = nil) { self.events = events }

    func setFacts(_ facts: LocalFileFacts, forFile fileName: String) {
        factsByFile[fileName] = facts
    }

    func setUnreadable(_ fileName: String) {
        unreadableFiles.insert(fileName)
    }

    func setCover(_ data: Data, forFile fileName: String) {
        covers[fileName] = data
    }

    func setOnRead(_ hook: @escaping @Sendable (String) async -> Void) {
        onRead = hook
    }

    func facts(atPath path: String) async -> LocalFileFacts? {
        let fileName = (path as NSString).lastPathComponent
        readPaths.append(path)
        if let onRead { await onRead(path) }
        if unreadableFiles.contains(fileName) { return nil }
        if let facts = factsByFile[fileName] { return facts }
        let container = LocalLibraryPolicies.Import.container(forFileName: fileName) ?? .unknown
        return LocalFileFacts(container: container, unreadable: true)
    }

    func coverData(atPath path: String) async -> Data? {
        let fileName = (path as NSString).lastPathComponent
        coverPaths.append(path)
        events?.record("cover")
        return covers[fileName]
    }
}

/// 文件端口：内存文件表；`commitNew` 目标存在抛冲突且不删；`remove` 记录调用。
private actor ImportFakeFiles: ImportFilePorting {
    private var contents: [String: Data] = [:]
    private let events: ImportEventRecorder?
    private(set) var adoptedPaths: [String] = []
    private(set) var removedPaths: [String] = []
    private(set) var writtenPaths: [String] = []
    private(set) var writtenData: [String: Data] = [:]
    private(set) var existsQueries: [String] = []
    private var location = DownloadSaveLocation(displayName: "下载",
                                                path: "Download/Music", isDefault: true)

    init(events: ImportEventRecorder? = nil) { self.events = events }

    func seed(_ path: String, data: Data = Data("existing".utf8)) {
        contents[path] = data
    }

    func data(at path: String) -> Data? { contents[path] }
    func hasFile(_ path: String) -> Bool { contents[path] != nil }
    func contentPaths() -> Set<String> { Set(contents.keys) }

    func destinationPath(for fileName: String) async -> String {
        "\(location.path)/\(fileName)"
    }

    func adopt(tempURL: URL, path: String) async throws(AppFailure) -> String {
        contents[path] = Data("adopted".utf8)
        adoptedPaths.append(path)
        return path
    }

    func commitNew(tempURL: URL, path: String) async throws(AppFailure) -> String {
        if contents[path] != nil { throw AppFailure.unknown("destination-exists") }
        events?.record("commit")
        contents[path] = Data("imported".utf8)
        adoptedPaths.append(path)
        return path
    }

    func read(at path: String) async -> Data? { contents[path] }

    func write(_ data: Data, path: String) async throws(AppFailure) -> String {
        contents[path] = data
        writtenPaths.append(path)
        writtenData[path] = data
        return path
    }

    func exists(at path: String) async -> Bool {
        existsQueries.append(path)
        return contents[path] != nil
    }

    func size(at path: String) async -> Int64? {
        contents[path].map { Int64($0.count) }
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
        guard contents[path] != nil else { return nil }
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return URL(fileURLWithPath: "/docs/" + path)
    }

    func saveLocation() async -> DownloadSaveLocation { location }

    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        location = DownloadSaveLocation(displayName: url.lastPathComponent,
                                        path: url.path, isDefault: false)
        return location
    }

    func resetSaveLocation() async {
        location = DownloadSaveLocation(displayName: "下载",
                                        path: "Download/Music", isDefault: true)
    }

    func baseDirectoryURL() async -> URL {
        URL(fileURLWithPath: "/docs", isDirectory: true)
    }
}

/// 记录写口：内存列表；`setInsertFailure(true)` 时批量插入返回空（模拟进记录失败）。
private actor ImportFakeRecords: LocalRecordWriting {
    private(set) var items: [DownloadItem] = []
    private var insertFails = false
    private(set) var insertBatches: [[ImportedRecordDraft]] = []

    func setInsertFailure(_ value: Bool) { insertFails = value }

    func seed(_ item: DownloadItem) { items.append(item) }

    func records() async -> [DownloadItem] { items }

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
    func enqueue(_ trackIDs: [TrackID]) async { batches.append(trackIDs) }
    var enqueued: [TrackID] { batches.flatMap { $0 } }
}

/// 去重判定：只有显式配置过的歌名才判重（返回非 nil = 同一首），其余一律不重复。
private actor ImportFakeDuplicates: LocalDuplicateJudging {
    private var duplicateTitles: Set<String> = []
    private(set) var askedCount = 0

    func markDuplicate(title: String) { duplicateTitles.insert(title) }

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

private final class ImportFakeLog: ImportLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func record(_ event: String) async {
        append(event)
    }
    private func append(_ event: String) {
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

private final class ImportEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func record(_ event: String) {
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
    let log: ImportFakeLog
    let events: ImportEventRecorder
    let engine: ImportEngine

    init() {
        let source = ImportFakeSource()
        let events = ImportEventRecorder()
        let tags = ImportFakeTags(events: events)
        let files = ImportFakeFiles(events: events)
        let records = ImportFakeRecords()
        let completion = ImportFakeCompletion()
        let duplicates = ImportFakeDuplicates()
        let diagnostics = ImportFakeDiagnostics()
        let log = ImportFakeLog()
        self.source = source
        self.tags = tags
        self.files = files
        self.records = records
        self.completion = completion
        self.duplicates = duplicates
        self.diagnostics = diagnostics
        self.log = log
        self.events = events
        self.engine = ImportEngine(source: source, tags: tags, files: files,
                                   records: records, completion: completion,
                                   duplicates: duplicates, diagnostics: diagnostics,
                                   log: log)
    }
}

private func importURL(_ fileName: String, folder: String = "imports") -> URL {
    URL(fileURLWithPath: "/\(folder)/\(fileName)")
}

private func inPlaceCandidate(_ fileName: String, bytes: Int64 = 5,
                              folder: String = "Download/Music") -> LocalImportCandidate {
    let url = URL(fileURLWithPath: "/docs/\(folder)/\(fileName)")
    return LocalImportCandidate(url: url, fileName: fileName, bytes: bytes,
                                container: LocalLibraryPolicies.Import.container(forFileName: fileName) ?? .mp3)
}

private func importFacts(title: String, artist: String = "周杰伦", album: String = "叶惠美",
                         duration: TimeInterval = 200, hasCover: Bool = false,
                         lyrics: String? = nil,
                         container: AudioContainer = .mp3) -> LocalFileFacts {
    LocalFileFacts(title: title, artist: artist, album: album, lyrics: lyrics,
                   duration: duration, hasCover: hasCover, container: container)
}

private func localRecord(fileName: String, localPath: String) -> DownloadItem {
    let track = DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue, raw: fileName),
                               title: fileName, artists: ["旧歌手"], album: "旧专辑",
                               duration: 100, coverURL: nil, platform: .local)
    return DownloadItem(track: track, requestedQuality: .standard, container: .mp3,
                        status: .completed, fileName: fileName, localPath: localPath,
                        origin: .localFile)
}

// MARK: - 测试

final class ImportEngineTests: XCTestCase {
    // MARK: 外部选择器：先抢后解析 / 进度 / 不摸源 URL

    func testExternalImportAcquiresFirstThenParsesAndImportsThree() async throws {
        let world = ImportTestHarness()
        let urls = [importURL("a.mp3"), importURL("b.mp3"), importURL("c.mp3")]
        for (index, url) in urls.enumerated() {
            await world.source.setStaged(url, bytes: 100, container: .mp3)
            await world.tags.setFacts(importFacts(title: "歌\(index)", artist: "歌手\(index)"),
                                      forFile: url.lastPathComponent)
        }
        let stream = await world.engine.progress()
        let collector = Task { () -> [ImportProgress] in
            var out: [ImportProgress] = []
            for await progress in stream {
                out.append(progress)
                if progress.phase == .importing, progress.total == 3, progress.finished == 3 { break }
            }
            return out
        }
        let report = await world.engine.importFiles(urls)
        let events = await collector.value

        let records = await world.records.items
        let acquireCalls = await world.source.acquireCalls
        let clearCalls = await world.source.clearCalls
        let readPaths = await world.tags.readPaths
        let existsQueries = await world.files.existsQueries

        XCTAssertEqual(report.importedCount, 3)
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(records.count, 3)
        XCTAssertEqual(acquireCalls, [urls])
        XCTAssertEqual(clearCalls, 1)
        XCTAssertTrue(events.contains { $0.phase == .acquiring })
        XCTAssertTrue(events.contains { $0.phase == .importing })
        XCTAssertEqual(events.last?.finished, 3)
        // 源 URL 不被引擎直接摸：标签只读 staging 路径；files.exists 不查源 URL。
        XCTAssertEqual(readPaths.count, 3)
        XCTAssertTrue(readPaths.allSatisfy { $0.hasPrefix("/staging/") })
        XCTAssertFalse(existsQueries.contains { $0.contains("/imports/") })
    }

    func testAcquireFailuresFlowIntoReportWithRealReason() async throws {
        let world = ImportTestHarness()
        let ok = importURL("ok.mp3")
        let bad = importURL("bad.mp3")
        let huge = importURL("huge.mp3")
        let expired = importURL("expired.mp3")
        await world.source.setStaged(ok, bytes: 100)
        await world.tags.setFacts(importFacts(title: "好"), forFile: "ok.mp3")
        await world.source.setAcquireFailure(bad, reason: .unsupportedType, detail: "不支持的扩展名 .lexClip")
        await world.source.setAcquireFailure(huge, reason: .tooLarge, detail: "超过 200MB")
        await world.source.setAcquireFailure(expired, reason: .tempExpired, detail: "选中的文件已不在原位置")

        let report = await world.engine.importFiles([ok, bad, huge, expired])
        let logEvents = world.log.events

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(report.failures.count, 3)
        XCTAssertEqual(Set(report.failures.map(\.reason)), [.unsupportedType, .tooLarge, .tempExpired])
        XCTAssertEqual(report.failureGroups.count, 3)
        XCTAssertTrue(report.summary.contains("导入 1 首"))
        XCTAssertTrue(report.summary.contains("文件已不在原位置 1 首"))
        XCTAssertTrue(logEvents.contains { $0.contains("import.fail bad.mp3 unsupportedType") })
        XCTAssertTrue(logEvents.contains { $0.contains("import.fail expired.mp3 tempExpired") })
        XCTAssertTrue(logEvents.contains { $0.contains("import.acquire.done") })
    }

    func testMissedStaysSeparateFromStorageFailuresAndBatchIsNotCapped() async throws {
        let world = ImportTestHarness()
        await world.source.setMissed(3, abortedEarly: true)
        let urls = (1...205).map { importURL("f\($0).mp3") }

        let report = await world.engine.importFiles(urls)
        let acquireCalls = await world.source.acquireCalls

        XCTAssertEqual(acquireCalls.first?.count, 205, "不再按 200 首截断")
        XCTAssertEqual(report.overflowCount, 0, "无硬上限就不报溢出")
        XCTAssertEqual(report.missedCount, 3)
        XCTAssertTrue(report.abortedEarly)
        XCTAssertEqual(report.failures.count, 0, "没赶上不应伪装成 storageFailed")
        XCTAssertTrue(report.summary.contains("未处理 3 首"))
        XCTAssertFalse(report.summary.contains("超出上限"))
        XCTAssertNotNil(report.missedNotice)
        XCTAssertNil(report.overflowNotice)
    }

    // MARK: 命名安全：盘上/冲突不覆盖

    func testNameCollisionWithUnrecordedDiskFileUsesUniqueNameAndNeverOverwrites() async throws {
        let world = ImportTestHarness()
        let url = importURL("周杰伦 - 晴天.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦"), forFile: url.lastPathComponent)
        await world.files.seed("Download/Music/周杰伦 - 晴天.mp3", data: Data("B".utf8))
        await world.source.setExistingNames(["周杰伦 - 晴天.mp3"])

        let report = await world.engine.importFiles([url])
        let bData = await world.files.data(at: "Download/Music/周杰伦 - 晴天.mp3")
        let hasSecond = await world.files.hasFile("Download/Music/周杰伦 - 晴天 2.mp3")
        let records = await world.records.items
        let removed = await world.files.removedPaths

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(bData, Data("B".utf8), "盘上已有未入库文件 B 必须原样保留")
        XCTAssertTrue(hasSecond)
        XCTAssertEqual(records.first?.fileName, "周杰伦 - 晴天 2.mp3")
        XCTAssertTrue(removed.isEmpty)
    }

    func testCommitNewConflictRetriesWithNextUniqueName() async throws {
        let world = ImportTestHarness()
        let url = importURL("周杰伦 - 晴天.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦"), forFile: url.lastPathComponent)
        // 盘上名字集合没给出（模拟并发/旧扫描漏），但目标确实存在 → commitNew 抛冲突 → 换名。
        await world.files.seed("Download/Music/周杰伦 - 晴天.mp3", data: Data("B".utf8))

        let report = await world.engine.importFiles([url])
        let bData = await world.files.data(at: "Download/Music/周杰伦 - 晴天.mp3")
        let hasSecond = await world.files.hasFile("Download/Music/周杰伦 - 晴天 2.mp3")
        let records = await world.records.items

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(bData, Data("B".utf8))
        XCTAssertTrue(hasSecond)
        XCTAssertEqual(records.first?.fileName, "周杰伦 - 晴天 2.mp3")
    }

    func testSameBatchDuplicateNamesGetIndexed() async throws {
        let world = ImportTestHarness()
        let first = importURL("first.mp3")
        let second = importURL("second.mp3")
        for url in [first, second] {
            await world.source.setStaged(url, bytes: 10)
            await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦"), forFile: url.lastPathComponent)
        }

        let report = await world.engine.importFiles([first, second])
        let records = await world.records.items

        XCTAssertEqual(report.importedCount, 2)
        XCTAssertEqual(Set(records.compactMap(\.fileName)), ["周杰伦 - 晴天.mp3", "周杰伦 - 晴天 2.mp3"])
    }

    func testDuplicateSongIsSkippedAndStagedDiscarded() async throws {
        let world = ImportTestHarness()
        let url = importURL("dup.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(importFacts(title: "晴天"), forFile: url.lastPathComponent)
        await world.duplicates.markDuplicate(title: "晴天")

        let report = await world.engine.importFiles([url])
        let discarded = await world.source.discarded
        let records = await world.records.items
        let hasFile = await world.files.hasFile("Download/Music/周杰伦 - 晴天.mp3")

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.duplicates, ["dup.mp3"])
        XCTAssertEqual(discarded.count, 1)
        XCTAssertTrue(records.isEmpty)
        XCTAssertFalse(hasFile)
    }

    // MARK: 读标 / 封面 / 歌词 / 补全

    func testCoverAndLyricsSidecarsWrittenAndSelfContainedNotEnqueued() async throws {
        let world = ImportTestHarness()
        let url = importURL("cover.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦", album: "叶惠美",
                                              duration: 200, hasCover: true,
                                              lyrics: "第一行\n第二行"), forFile: url.lastPathComponent)
        await world.tags.setCover(Data("JPEG".utf8), forFile: url.lastPathComponent)

        let report = await world.engine.importFiles([url])
        let coverData = await world.files.data(at: "Download/Cover/周杰伦 - 晴天.jpg")
        let lyricsData = await world.files.data(at: "Download/Lyrics/周杰伦 - 晴天.lrc")
        let records = await world.records.items
        let enqueued = await world.completion.enqueued

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(coverData, Data("JPEG".utf8))
        XCTAssertEqual(lyricsData, Data("第一行\n第二行".utf8))
        let record = records.first
        XCTAssertEqual(record?.track.coverURL, "Download/Cover/周杰伦 - 晴天.jpg")
        XCTAssertEqual(record?.fileFacts?.lyrics, "第一行\n第二行")
        XCTAssertEqual(record?.fileFacts?.hasCover, true)
        XCTAssertTrue(enqueued.isEmpty, "自带完整标签/封面/歌词不应入补全队列")
    }

    func testCoverBytesAreReadBeforeCommitMovesStagingFile() async throws {
        let world = ImportTestHarness()
        let url = importURL("cover-order.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(importFacts(title: "有封面", artist: "歌手", hasCover: true),
                                  forFile: url.lastPathComponent)
        await world.tags.setCover(Data("JPEG".utf8), forFile: url.lastPathComponent)

        let report = await world.engine.importFiles([url])
        let events = world.events.events
        let coverIndex = try XCTUnwrap(events.firstIndex(of: "cover"), "应读取内嵌封面")
        let commitIndex = try XCTUnwrap(events.firstIndex(of: "commit"), "应落目的文件")
        let cover = await world.files.data(at: "Download/Cover/歌手 - 有封面.jpg")

        XCTAssertLessThan(coverIndex, commitIndex, "封面必须在 commitNew 移走 staging 文件前读取")
        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(cover, Data("JPEG".utf8))
    }

    func testMissingFieldsStillImportsAndEnqueuesCompletion() async throws {
        let world = ImportTestHarness()
        let url = importURL("missing.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(LocalFileFacts(title: "只有歌名", artist: nil, album: nil,
                                                 duration: 0, hasCover: false, container: .mp3),
                                  forFile: url.lastPathComponent)

        let report = await world.engine.importFiles([url])
        let records = await world.records.items
        let enqueued = await world.completion.enqueued

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(enqueued.count, 1)
        XCTAssertEqual(enqueued.first?.key, records.first?.track.id.key)
    }

    func testUnreadableFactsStillImportsWithFallbackAndIsMarkedUnreadable() async throws {
        let world = ImportTestHarness()
        let url = importURL("broken.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setUnreadable("broken.mp3")

        let report = await world.engine.importFiles([url])
        let records = await world.records.items
        let enqueued = await world.completion.enqueued

        XCTAssertEqual(report.importedCount, 1)
        let record = records.first
        XCTAssertEqual(record?.fileFacts?.unreadable, true)
        XCTAssertEqual(record?.track.title, "broken")
        XCTAssertEqual(record?.track.artists, [LocalLibraryPolicies.Import.unknownArtist])
        XCTAssertEqual(record?.fileName, "未知歌手 - broken.mp3")
        XCTAssertEqual(enqueued.count, 1)
    }

    // MARK: 取消 / 回滚

    func testCancelOnSecondFileKeepsFirstAndDiscardsSecondStaged() async throws {
        let world = ImportTestHarness()
        let first = importURL("a.mp3")
        let second = importURL("b.mp3")
        for url in [first, second] {
            await world.source.setStaged(url, bytes: 10)
            // 标签歌名是纯歌名（不带上扩展名），文件名应由 歌手 - 歌名.mp3 生成。
            let title = (url.lastPathComponent as NSString).deletingPathExtension
            await world.tags.setFacts(importFacts(title: title, artist: "歌手"),
                                      forFile: url.lastPathComponent)
        }
        let engine = world.engine
        await world.tags.setOnRead { path in
            if path.hasSuffix("/b.mp3") { await engine.cancelImport() }
        }

        let report = await world.engine.importFiles([first, second])
        let records = await world.records.items
        let discarded = await world.source.discarded
        let hasB = await world.files.hasFile("Download/Music/歌手 - b.mp3")
        let clearCalls = await world.source.clearCalls

        XCTAssertTrue(report.cancelled)
        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.fileName, "歌手 - a.mp3")
        XCTAssertFalse(hasB)
        XCTAssertTrue(discarded.contains { $0.originalName == "b.mp3" })
        XCTAssertEqual(clearCalls, 1)
    }

    func testBatchInsertFailureRollsBackExternalFilesAndSidecars() async throws {
        let world = ImportTestHarness()
        let url = importURL("rollback.mp3")
        await world.source.setStaged(url, bytes: 10)
        await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦", album: "叶惠美",
                                              duration: 200, hasCover: true, lyrics: "词"),
                                  forFile: url.lastPathComponent)
        await world.tags.setCover(Data("JPEG".utf8), forFile: url.lastPathComponent)
        await world.records.setInsertFailure(true)

        let report = await world.engine.importFiles([url])
        let audio = await world.files.hasFile("Download/Music/周杰伦 - 晴天.mp3")
        let cover = await world.files.hasFile("Download/Cover/周杰伦 - 晴天.jpg")
        let lyrics = await world.files.hasFile("Download/Lyrics/周杰伦 - 晴天.lrc")
        let records = await world.records.items
        let clearCalls = await world.source.clearCalls

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.failures.first?.reason, .storageFailed)
        XCTAssertFalse(audio)
        XCTAssertFalse(cover)
        XCTAssertFalse(lyrics)
        XCTAssertTrue(records.isEmpty)
        XCTAssertEqual(clearCalls, 1)
    }

    // MARK: App 内就地认领（不复制/不改名/不删源）

    func testInPlaceClaimDoesNotCopyRenameOrDeleteSource() async throws {
        let world = ImportTestHarness()
        let name = "旧歌.mp3"
        await world.files.seed("Download/Music/\(name)", data: Data("AUDIO".utf8))
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手", album: "旧专辑",
                                              duration: 120, container: .mp3), forFile: name)
        let candidate = inPlaceCandidate(name)
        await world.source.setCandidates([candidate])

        let report = await world.engine.claimAppFolderFiles([candidate])
        let adopted = await world.files.adoptedPaths
        let removed = await world.files.removedPaths
        let acquireCalls = await world.source.acquireCalls
        let sourceData = await world.files.data(at: "Download/Music/\(name)")
        let records = await world.records.items

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertTrue(adopted.isEmpty, "就地认领不得 copy/move")
        XCTAssertTrue(removed.isEmpty, "就地认领不得删源")
        XCTAssertTrue(acquireCalls.isEmpty, "就地认领不走 acquire")
        XCTAssertEqual(sourceData, Data("AUDIO".utf8))
        let record = records.first
        XCTAssertEqual(record?.fileName, name)
        XCTAssertEqual(record?.localPath, "Download/Music/\(name)")
        XCTAssertEqual(record?.track.title, "旧歌")
        XCTAssertEqual(record?.track.artists, ["旧歌手"])
    }

    /// 同一路径再次认领：按「已认领」直接跳过（不需要再判重/再写盘），源文件原样保留。
    func testInPlaceClaimTwiceSkipsAlreadyClaimedPathAndKeepsSource() async throws {
        let world = ImportTestHarness()
        let name = "旧歌.mp3"
        await world.files.seed("Download/Music/\(name)", data: Data("AUDIO".utf8))
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手"), forFile: name)
        let candidate = inPlaceCandidate(name)

        let first = await world.engine.claimAppFolderFiles([candidate])
        let second = await world.engine.claimAppFolderFiles([candidate])
        let records = await world.records.items
        let removed = await world.files.removedPaths
        let sourceData = await world.files.data(at: "Download/Music/\(name)")
        let insertBatches = await world.records.insertBatches

        XCTAssertEqual(first.importedCount, 1)
        XCTAssertEqual(second.importedCount, 0)
        XCTAssertEqual(second.duplicates, [name], "已认领路径按重复跳过")
        XCTAssertEqual(insertBatches.count, 1, "第二次不应再批量写记录")
        XCTAssertTrue(second.failures.isEmpty)
        XCTAssertEqual(records.count, 1)
        XCTAssertTrue(removed.isEmpty)
        XCTAssertEqual(sourceData, Data("AUDIO".utf8))
    }

    /// 不同路径、同一首歌（同名同歌手）：走唯一去重口，跳过并保留未登记文件（不删/不改名）。
    func testInPlaceDifferentPathSameSongIsSkippedAsDuplicate() async throws {
        let world = ImportTestHarness()
        await world.files.seed("Download/Music/旧歌.mp3", data: Data("A.mp3".utf8))
        await world.files.seed("Download/Music/旧歌副本.mp3", data: Data("COPY".utf8))
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手"), forFile: "旧歌.mp3")
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手"), forFile: "旧歌副本.mp3")
        let first = await world.engine.claimAppFolderFiles([inPlaceCandidate("旧歌.mp3")])
        await world.duplicates.markDuplicate(title: "旧歌")

        let second = await world.engine.claimAppFolderFiles([inPlaceCandidate("旧歌副本.mp3")])
        let records = await world.records.items
        let copyData = await world.files.data(at: "Download/Music/旧歌副本.mp3")
        let removed = await world.files.removedPaths

        XCTAssertEqual(first.importedCount, 1)
        XCTAssertEqual(second.importedCount, 0)
        XCTAssertEqual(second.duplicates, ["旧歌副本.mp3"])
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(copyData, Data("COPY".utf8), "被判重的未登记文件必须原样保留")
        XCTAssertTrue(removed.isEmpty)
    }

    func testInPlaceRollbackKeepsSourceAndRemovesOnlyNewSidecars() async throws {
        let world = ImportTestHarness()
        let name = "旧歌.mp3"
        await world.files.seed("Download/Music/\(name)", data: Data("AUDIO".utf8))
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手", album: "旧专辑",
                                              duration: 120, hasCover: true, lyrics: "旧词"),
                                  forFile: name)
        await world.tags.setCover(Data("IMG".utf8), forFile: name)
        await world.records.setInsertFailure(true)

        let report = await world.engine.claimAppFolderFiles([inPlaceCandidate(name)])
        let sourceData = await world.files.data(at: "Download/Music/\(name)")
        let removed = await world.files.removedPaths
        let records = await world.records.items

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.failures.first?.reason, .storageFailed)
        XCTAssertEqual(sourceData, Data("AUDIO".utf8), "回滚绝不能删源")
        XCTAssertTrue(removed.contains("Download/Cover/旧歌.jpg"))
        XCTAssertTrue(removed.contains("Download/Lyrics/旧歌.lrc"))
        XCTAssertFalse(removed.contains("Download/Music/\(name)"))
        XCTAssertTrue(records.isEmpty)
    }

    func testInPlacePreservesExistingSidecarsAndPicksUpCoverURL() async throws {
        let world = ImportTestHarness()
        let name = "旧歌.mp3"
        await world.files.seed("Download/Music/\(name)", data: Data("AUDIO".utf8))
        await world.files.seed("Download/Cover/旧歌.jpg", data: Data("OLDCOVER".utf8))
        await world.files.seed("Download/Lyrics/旧歌.lrc", data: Data("旧歌词".utf8))
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手", duration: 120,
                                              hasCover: false, lyrics: nil), forFile: name)

        let report = await world.engine.claimAppFolderFiles([inPlaceCandidate(name)])
        let records = await world.records.items
        let coverData = await world.files.data(at: "Download/Cover/旧歌.jpg")
        let written = await world.files.writtenPaths

        XCTAssertEqual(report.importedCount, 1)
        let record = records.first
        XCTAssertEqual(record?.track.coverURL, "Download/Cover/旧歌.jpg")
        XCTAssertEqual(record?.fileFacts?.hasCover, true)
        XCTAssertEqual(record?.fileFacts?.lyrics, "旧歌词")
        XCTAssertEqual(coverData, Data("OLDCOVER".utf8), "旧封面旁车不得被覆盖")
        XCTAssertFalse(written.contains("Download/Cover/旧歌.jpg"))
        XCTAssertFalse(written.contains("Download/Lyrics/旧歌.lrc"))
    }

    func testInPlaceRejectsUnsupportedAndTooLargeWithoutTouchingFile() async throws {
        let world = ImportTestHarness()
        await world.files.seed("Download/Music/坏.ape", data: Data("x".utf8))
        await world.files.seed("Download/Music/大.wav", data: Data("x".utf8))
        let bad = inPlaceCandidate("坏.ape", bytes: 5)
        let huge = LocalImportCandidate(url: URL(fileURLWithPath: "/docs/Download/Music/大.wav"),
                                        fileName: "大.wav",
                                        bytes: LocalLibraryPolicies.Import.maxFileBytes + 1,
                                        container: .wav)

        let report = await world.engine.claimAppFolderFiles([bad, huge])
        let removed = await world.files.removedPaths
        let records = await world.records.items
        let enqueued = await world.completion.enqueued

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(Set(report.failures.map(\.reason)), [.unsupportedType, .tooLarge])
        XCTAssertTrue(removed.isEmpty)
        XCTAssertTrue(records.isEmpty)
        XCTAssertTrue(enqueued.isEmpty)
    }

    func testAppFolderAudioFilesListsOnlyUnclaimed() async throws {
        let world = ImportTestHarness()
        await world.records.seed(localRecord(fileName: "a.mp3", localPath: "Download/Music/a.mp3"))
        let a = inPlaceCandidate("a.mp3")
        let b = inPlaceCandidate("b.mp3")
        await world.source.setCandidates([a, b])

        let listed = await world.engine.appFolderAudioFiles()

        XCTAssertEqual(listed.map(\.fileName), ["b.mp3"])
    }

    func testAppFolderAudioFilesPassesCustomSaveDirectoryToSource() async throws {
        let world = ImportTestHarness()
        let custom = URL(fileURLWithPath: "/custom/music", isDirectory: true)
        _ = try await world.files.setSaveLocation(url: custom)
        await world.source.setCandidates([])

        _ = await world.engine.appFolderAudioFiles()
        _ = await world.engine.importFiles([importURL("x.mp3")])
        let extraQueries = await world.source.appFolderExtraQueries
        let nameQueries = await world.source.existingNameExtraQueries
        let acquireQueries = await world.source.acquireExtraQueries

        XCTAssertEqual(extraQueries.last ?? nil, custom)
        XCTAssertEqual(nameQueries.last ?? nil, custom)
        XCTAssertEqual(acquireQueries.last ?? nil, custom,
                       "acquire 判断库目录归属也要拿到自定义保存位置")
    }

    // MARK: T48（2026-12-28）：App 内文件夹导入（候选列出 → 同一套 importFiles 引擎）

    /// 老板目标：有歌时也正常显示导入、最后统一去重；App 内候选走与系统选择器同一条 staged 路径，
    /// 新歌复制进库，重复的只丢 staging 不碰源文件，报告在最后给出。
    func testAppFolderImportFlowStagesCandidatesAndDedupesAtEnd() async throws {
        let world = ImportTestHarness()
        await world.records.seed(localRecord(fileName: "旧歌.mp3", localPath: "Download/Music/旧歌.mp3"))
        let dup = URL(fileURLWithPath: "/docs/Download_backup/dup.mp3")
        let fresh = URL(fileURLWithPath: "/docs/Download_backup/fresh.mp3")
        let candidates = [LocalImportCandidate(url: dup, fileName: "dup.mp3", bytes: 10, container: .mp3),
                          LocalImportCandidate(url: fresh, fileName: "fresh.mp3", bytes: 12, container: .mp3)]
        await world.source.setCandidates(candidates)
        await world.source.setStaged(dup, bytes: 10, container: .mp3)
        await world.source.setStaged(fresh, bytes: 12, container: .mp3)
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手", duration: 120),
                                  forFile: "dup.mp3")
        await world.tags.setFacts(importFacts(title: "新歌", artist: "新歌手", duration: 180),
                                  forFile: "fresh.mp3")
        await world.duplicates.markDuplicate(title: "旧歌")

        let listed = await world.engine.appFolderAudioFiles()
        XCTAssertEqual(listed.map(\.fileName), ["dup.mp3", "fresh.mp3"],
                       "候选全部列出（含身份重复的；只按已认领路径过滤）")
        let report = await world.engine.importFiles(listed.map(\.url))
        let records = await world.records.items
        let acquired = await world.source.acquireCalls
        let importedFile = await world.files.hasFile("Download/Music/新歌手 - 新歌.mp3")
        let discarded = await world.source.discarded

        XCTAssertEqual(acquired, [[dup, fresh]], "App 内候选走同一条 staged 路径（先暂存再解析）")
        XCTAssertEqual(report.importedCount, 1, "新的那首照常导入")
        XCTAssertEqual(report.duplicates, ["dup.mp3"], "重复的照常走完进度、最后统一报告")
        XCTAssertEqual(records.count, 2, "已有 1 首 + 新导入 1 首；重复的不新增记录")
        XCTAssertTrue(importedFile, "新歌复制进库目录（同一 commitNew 路径）")
        XCTAssertEqual(discarded.map(\.originalName), ["dup.mp3"], "重复的只丢 staging，不碰源文件")
    }

    /// 目标：没有歌曲（空库）时直接全部导入——候选全部列出、全部入库、无重复报告。
    func testAppFolderImportWithEmptyLibraryImportsEveryCandidate() async throws {
        let world = ImportTestHarness()
        let a = URL(fileURLWithPath: "/docs/Download_backup/a.mp3")
        let b = URL(fileURLWithPath: "/docs/Download_backup/b.mp3")
        let candidates = [LocalImportCandidate(url: a, fileName: "a.mp3", bytes: 10, container: .mp3),
                          LocalImportCandidate(url: b, fileName: "b.mp3", bytes: 12, container: .mp3)]
        await world.source.setCandidates(candidates)
        await world.source.setStaged(a, bytes: 10, container: .mp3)
        await world.source.setStaged(b, bytes: 12, container: .mp3)
        await world.tags.setFacts(importFacts(title: "甲", artist: "歌手甲", duration: 100), forFile: "a.mp3")
        await world.tags.setFacts(importFacts(title: "乙", artist: "歌手乙", duration: 120), forFile: "b.mp3")

        let listed = await world.engine.appFolderAudioFiles()
        let report = await world.engine.importFiles(listed.map(\.url))
        let records = await world.records.items

        XCTAssertEqual(listed.map(\.fileName), ["a.mp3", "b.mp3"], "空库时候选全部列出")
        XCTAssertEqual(report.importedCount, 2, "空库时全部导入")
        XCTAssertTrue(report.duplicates.isEmpty)
        XCTAssertEqual(Set(records.compactMap(\.localPath)),
                       ["Download/Music/歌手甲 - 甲.mp3", "Download/Music/歌手乙 - 乙.mp3"])
    }

    // MARK: 选择器 URL 分类 / 大批量 / 取消（一次性导入全部）

    /// picker 返回的 Inbox 副本必须当外部文件先抢进 staging，不能按 Documents 路径就地认领。
    func testPickedInboxURLIsAlwaysStagedAndNotClaimedInPlace() async throws {
        let world = ImportTestHarness()
        let name = "旧歌.mp3"
        let picked = URL(fileURLWithPath: "/docs/Inbox/\(name)")
        await world.source.setStaged(picked, bytes: 10, container: .mp3)
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手", album: "旧专辑",
                                              duration: 120, container: .mp3), forFile: name)

        let report = await world.engine.importFiles([picked])
        let acquireCalls = await world.source.acquireCalls
        let adopted = await world.files.adoptedPaths
        let removed = await world.files.removedPaths
        let records = await world.records.items
        let inboxData = await world.files.data(at: "Download/Music/\(name)")

        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(acquireCalls, [[picked]], "picker URL 必须走 acquire/staging")
        XCTAssertTrue(adopted.contains("Download/Music/旧歌手 - 旧歌.mp3"))
        XCTAssertFalse(adopted.contains("Download/Music/\(name)"), "Inbox 路径不得就地认领")
        XCTAssertTrue(removed.isEmpty)
        XCTAssertNil(inboxData)
        XCTAssertEqual(records.first?.localPath, "Download/Music/旧歌手 - 旧歌.mp3")
        XCTAssertEqual(report.overflowCount, 0)
    }

    /// 同一次选择里即使路径看起来在 Download/Music，也必须全部送进 staging 再导入。
    func testPickedURLsAllStageEvenWhenPathLooksLibraryInternal() async throws {
        let world = ImportTestHarness()
        let insideName = "旧歌.mp3"
        let inside = URL(fileURLWithPath: "/docs/Download/Music/\(insideName)")
        await world.files.seed("Download/Music/\(insideName)", data: Data("AUDIO".utf8))
        await world.source.setStaged(inside, bytes: 5, container: .mp3)
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手", duration: 120),
                                  forFile: insideName)

        let external = importURL("外面.mp3")
        await world.source.setStaged(external, bytes: 10, container: .mp3)
        await world.tags.setFacts(importFacts(title: "外面", artist: "外歌手", duration: 100),
                                  forFile: "外面.mp3")

        let report = await world.engine.importFiles([inside, external])
        let acquireCalls = await world.source.acquireCalls
        let records = await world.records.items
        let insideData = await world.files.data(at: "Download/Music/\(insideName)")
        let adopted = await world.files.adoptedPaths
        let clearCalls = await world.source.clearCalls

        XCTAssertEqual(report.importedCount, 2)
        XCTAssertEqual(acquireCalls, [[inside, external]], "picker URL 全部先暂存，不按目录路径分流")
        XCTAssertTrue(adopted.contains("Download/Music/旧歌手 - 旧歌.mp3"))
        XCTAssertTrue(adopted.contains("Download/Music/外歌手 - 外面.mp3"))
        XCTAssertFalse(adopted.contains("Download/Music/\(insideName)"), "原文件不得被复制/覆盖")
        XCTAssertEqual(insideData, Data("AUDIO".utf8), "用户原文件保持不动")
        XCTAssertEqual(Set(records.compactMap(\.localPath)),
                       ["Download/Music/旧歌手 - 旧歌.mp3", "Download/Music/外歌手 - 外面.mp3"])
        XCTAssertEqual(clearCalls, 1)
    }

    /// 已登记路径被重新选中：仍先暂存，再按唯一去重口判重，不能直接信任路径。
    func testPickedAlreadyClaimedFileStillStagesThenDeduplicates() async throws {
        let world = ImportTestHarness()
        let name = "旧歌.mp3"
        let picked = URL(fileURLWithPath: "/docs/Download/Music/\(name)")
        await world.records.seed(localRecord(fileName: name, localPath: "Download/Music/\(name)"))
        await world.source.setStaged(picked, bytes: 10, container: .mp3)
        await world.tags.setFacts(importFacts(title: "旧歌", artist: "旧歌手"), forFile: name)
        await world.duplicates.markDuplicate(title: "旧歌")

        let report = await world.engine.importFiles([picked])
        let acquireCalls = await world.source.acquireCalls
        let insertBatches = await world.records.insertBatches
        let removed = await world.files.removedPaths
        let records = await world.records.items

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertEqual(report.duplicates, [name])
        XCTAssertTrue(report.summary.contains("跳过重复 1 首"))
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(acquireCalls, [[picked]], "重复也要先走暂存再按去重口判")
        XCTAssertTrue(insertBatches.isEmpty)
        XCTAssertTrue(removed.isEmpty)
        XCTAssertEqual(records.count, 1)
    }

    /// 一次选择 250 个文件：全部进列表、无 200 截断/overflow，进度总数与逐首更新正确。
    func testPickedBatchOverOldLimitImportsAllAndProgressReachesFullTotal() async throws {
        let world = ImportTestHarness()
        let count = 250
        let urls = (1...count).map { importURL("f\($0).mp3") }
        for url in urls {
            await world.source.setStaged(url, bytes: 10, container: .mp3)
        }

        let stream = await world.engine.progress()
        let collector = Task { () -> [ImportProgress] in
            var events: [ImportProgress] = []
            for await progress in stream {
                events.append(progress)
                if progress.phase == .importing, progress.total == count, progress.finished == count { break }
            }
            return events
        }
        let report = await world.engine.importFiles(urls)
        let events = await collector.value
        let records = await world.records.items
        let acquireCalls = await world.source.acquireCalls
        let removed = await world.files.removedPaths

        XCTAssertEqual(report.importedCount, count)
        XCTAssertEqual(records.count, count)
        XCTAssertTrue(report.summary.contains("导入 250 首"))
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertTrue(report.duplicates.isEmpty)
        XCTAssertEqual(report.overflowCount, 0)
        XCTAssertNil(report.overflowNotice)
        XCTAssertEqual(acquireCalls, [urls])
        XCTAssertTrue(removed.isEmpty)
        XCTAssertEqual(events.last?.phase, .importing)
        XCTAssertEqual(events.last?.total, count)
        XCTAssertEqual(events.last?.finished, count)
        XCTAssertEqual(events.filter { $0.phase == .importing }.count, count + 1,
                       "初始 0/N + 每首一条进度")
    }

    /// 一次选择 250 个库外文件：全部暂存并导入，无 200 截断/overflow。
    func testExternalBatchOverOldLimitImportsAllWithoutOverflow() async throws {
        let world = ImportTestHarness()
        let urls = (1...250).map { importURL("e\($0).mp3") }
        for url in urls {
            await world.source.setStaged(url, bytes: 10, container: .mp3)
        }
        await world.source.setCandidates([])

        let report = await world.engine.importFiles(urls)
        let acquireCalls = await world.source.acquireCalls
        let records = await world.records.items
        let clearCalls = await world.source.clearCalls

        XCTAssertEqual(report.importedCount, 250)
        XCTAssertEqual(records.count, 250)
        XCTAssertEqual(acquireCalls, [urls])
        XCTAssertEqual(report.overflowCount, 0)
        XCTAssertNil(report.overflowNotice)
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(clearCalls, 1)
    }

    /// 就地认领中途取消：第一首保留，第二首停、后续不再读，源文件全部原样保留。
    func testInPlaceCancelOnSecondFileKeepsFirstAndStopsRemaining() async throws {
        let world = ImportTestHarness()
        let names = ["a.mp3", "b.mp3", "c.mp3"]
        var candidates: [LocalImportCandidate] = []
        for name in names {
            await world.files.seed("Download/Music/\(name)", data: Data("AUDIO".utf8))
            await world.tags.setFacts(importFacts(title: (name as NSString).deletingPathExtension,
                                                  artist: "歌手"), forFile: name)
            candidates.append(inPlaceCandidate(name))
        }
        let engine = world.engine
        await world.tags.setOnRead { path in
            if path.hasSuffix("/b.mp3") { await engine.cancelImport() }
        }

        let report = await engine.claimAppFolderFiles(candidates)
        let records = await world.records.items
        let readPaths = await world.tags.readPaths
        let removed = await world.files.removedPaths
        let bData = await world.files.data(at: "Download/Music/b.mp3")
        let cData = await world.files.data(at: "Download/Music/c.mp3")

        XCTAssertTrue(report.cancelled)
        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.fileName, "a.mp3")
        XCTAssertEqual(bData, Data("AUDIO".utf8))
        XCTAssertEqual(cData, Data("AUDIO".utf8))
        XCTAssertFalse(readPaths.contains { $0.hasSuffix("/c.mp3") }, "取消后不再读后续文件")
        XCTAssertTrue(removed.isEmpty)
    }

    // MARK: 多选文件导入（所有 picker 路径一律暂存；Inbox/Download_backup 不就地；690 首不截断）

    /// Inbox 与 Download_backup 路径的 picker URL：一律先暂存再解析；记录保留内嵌元数据；
    /// 进度 total = 选中的文件数。
    func testPickedInboxAndBackupStyleFilesStageAllAndKeepEmbeddedMetadata() async throws {
        let world = ImportTestHarness()
        let first = URL(fileURLWithPath: "/docs/Inbox/01.mp3")
        let second = URL(fileURLWithPath: "/docs/Download_backup/02.flac")
        await world.source.setStaged(first, bytes: 10, container: .mp3)
        await world.source.setStaged(second, bytes: 12, container: .flac)
        await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦", album: "叶惠美",
                                              duration: 269, hasCover: true, lyrics: "故事的小黄花",
                                              container: .mp3), forFile: "01.mp3")
        await world.tags.setCover(Data("JPEG1".utf8), forFile: "01.mp3")
        await world.tags.setFacts(importFacts(title: "夜曲", artist: "周杰伦", album: "十一月的萧邦",
                                              duration: 221, hasCover: true, lyrics: "为你弹奏肖邦的夜曲",
                                              container: .flac), forFile: "02.flac")
        await world.tags.setCover(Data("JPEG2".utf8), forFile: "02.flac")

        let stream = await world.engine.progress()
        let collector = Task { () -> [ImportProgress] in
            var out: [ImportProgress] = []
            for await progress in stream {
                out.append(progress)
                if progress.phase == .importing, progress.total == 2, progress.finished == 2 { break }
            }
            return out
        }
        let report = await world.engine.importFiles([first, second])
        let events = await collector.value
        let records = await world.records.items
        let acquireCalls = await world.source.acquireCalls
        let adopted = await world.files.adoptedPaths
        let removed = await world.files.removedPaths
        let discarded = await world.source.discarded
        let clearCalls = await world.source.clearCalls
        let enqueued = await world.completion.enqueued

        XCTAssertEqual(report.importedCount, 2)
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(acquireCalls, [[first, second]], "Inbox/Download_backup 路径都走 acquire")
        XCTAssertTrue(adopted.contains("Download/Music/周杰伦 - 晴天.mp3"))
        XCTAssertTrue(adopted.contains("Download/Music/周杰伦 - 夜曲.flac"))
        XCTAssertFalse(adopted.contains("Download/Music/01.mp3"), "Inbox 文件不得就地认领")
        XCTAssertTrue(removed.isEmpty, "不得删除源文件")
        XCTAssertTrue(discarded.isEmpty, "全部暂存成功，不应丢弃")
        XCTAssertEqual(clearCalls, 1)
        XCTAssertTrue(enqueued.isEmpty, "嵌入元数据完整时不应入补全队列")
        XCTAssertTrue(events.contains { $0.phase == .acquiring && $0.total == 2 },
                      "取回阶段 total 应为选中文件数")
        XCTAssertEqual(events.filter { $0.phase == .importing }.first?.total, 2)
        XCTAssertEqual(events.filter { $0.phase == .importing }.last?.finished, 2)

        let byName = Dictionary(uniqueKeysWithValues: records.compactMap { item in
            item.fileName.map { ($0, item) }
        })
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.track.title, "晴天")
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.track.artists, ["周杰伦"])
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.track.album, "叶惠美")
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.track.duration, 269)
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.track.coverURL, "Download/Cover/周杰伦 - 晴天.jpg")
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.fileFacts?.lyrics, "故事的小黄花")
        XCTAssertEqual(byName["周杰伦 - 晴天.mp3"]?.localPath, "Download/Music/周杰伦 - 晴天.mp3")
        XCTAssertEqual(byName["周杰伦 - 夜曲.flac"]?.track.title, "夜曲")
        XCTAssertEqual(byName["周杰伦 - 夜曲.flac"]?.track.album, "十一月的萧邦")
        XCTAssertEqual(byName["周杰伦 - 夜曲.flac"]?.track.duration, 221)
        XCTAssertEqual(byName["周杰伦 - 夜曲.flac"]?.fileFacts?.lyrics, "为你弹奏肖邦的夜曲")
        XCTAssertEqual(byName["周杰伦 - 夜曲.flac"]?.localPath, "Download/Music/周杰伦 - 夜曲.flac")
    }

    /// 多选文件里混入不支持格式：支持的逐首暂存导入，不支持的逐首报告失败，不拖垮整批。
    func testMultiFilePickerStagesSupportedAndReportsUnsupported() async throws {
        let world = ImportTestHarness()
        let base = "/external/我的歌"
        let a = URL(fileURLWithPath: "\(base)/a.mp3")
        let b = URL(fileURLWithPath: "\(base)/b.flac")
        let cover = URL(fileURLWithPath: "\(base)/cover.jpg")
        let readme = URL(fileURLWithPath: "\(base)/readme.txt")
        await world.source.setStaged(a, bytes: 10, container: .mp3)
        await world.source.setStaged(b, bytes: 12, container: .flac)
        await world.source.setAcquireFailure(cover, reason: .unsupportedType,
                                             detail: "不支持的扩展名 .jpg")
        await world.source.setAcquireFailure(readme, reason: .unsupportedType,
                                             detail: "不支持的扩展名 .txt")
        await world.tags.setFacts(importFacts(title: "晴天", artist: "周杰伦", album: "叶惠美",
                                              duration: 269, container: .mp3), forFile: "a.mp3")
        await world.tags.setFacts(importFacts(title: "夜曲", artist: "周杰伦", album: "十一月的萧邦",
                                              duration: 221, container: .flac), forFile: "b.flac")

        let stream = await world.engine.progress()
        let collector = Task { () -> [ImportProgress] in
            var out: [ImportProgress] = []
            for await progress in stream {
                out.append(progress)
                if progress.phase == .importing, progress.total == 4, progress.finished == 4 { break }
            }
            return out
        }
        let report = await world.engine.importFiles([a, cover, b, readme])
        let events = await collector.value
        let records = await world.records.items
        let acquireCalls = await world.source.acquireCalls
        let adopted = await world.files.adoptedPaths
        let removed = await world.files.removedPaths
        let readPaths = await world.tags.readPaths
        let clearCalls = await world.source.clearCalls

        XCTAssertEqual(report.importedCount, 2)
        XCTAssertEqual(report.failures.count, 2)
        XCTAssertEqual(Set(report.failures.map(\.reason)), [.unsupportedType])
        XCTAssertEqual(Set(report.failures.map(\.fileName)), ["cover.jpg", "readme.txt"])
        XCTAssertEqual(acquireCalls, [[a, cover, b, readme]])
        XCTAssertEqual(adopted.count, 2, "只有支持的两个文件落库")
        XCTAssertTrue(removed.isEmpty)
        XCTAssertTrue(readPaths.allSatisfy { $0.hasPrefix("/staging/") }, "只读 staging 副本")
        XCTAssertEqual(clearCalls, 1)
        XCTAssertTrue(events.contains { $0.phase == .acquiring && $0.total == 4 })
        XCTAssertEqual(events.filter { $0.phase == .importing }.last?.total, 4)
        XCTAssertEqual(Set(records.compactMap(\.fileName)),
                       ["周杰伦 - 晴天.mp3", "周杰伦 - 夜曲.flac"])
    }

    /// 690 个 picker 文件：全部暂存并导入，无数量截断，进度总数/完成数正确（V2 真机批量入口的逻辑判据）。
    func testPicked690FilesStageAllAndImportWithoutCap() async throws {
        let world = ImportTestHarness()
        let count = 690
        let urls = (1...count).map { importURL("s\($0).mp3") }
        for url in urls {
            await world.source.setStaged(url, bytes: 10, container: .mp3)
        }

        let stream = await world.engine.progress()
        let collector = Task { () -> [ImportProgress] in
            var events: [ImportProgress] = []
            for await progress in stream {
                events.append(progress)
                if progress.phase == .importing, progress.total == count, progress.finished == count { break }
            }
            return events
        }
        let report = await world.engine.importFiles(urls)
        let events = await collector.value
        let records = await world.records.items
        let acquireCalls = await world.source.acquireCalls
        let adopted = await world.files.adoptedPaths
        let clearCalls = await world.source.clearCalls

        XCTAssertEqual(report.importedCount, count)
        XCTAssertEqual(records.count, count)
        XCTAssertEqual(acquireCalls, [urls])
        XCTAssertEqual(adopted.count, count)
        XCTAssertEqual(clearCalls, 1)
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(report.overflowCount, 0)
        XCTAssertEqual(events.last?.phase, .importing)
        XCTAssertEqual(events.last?.total, count)
        XCTAssertEqual(events.last?.finished, count)
    }

    /// 空选择：没有失败项、没有记录，报告是「没有可导入的文件」，也不能再扫描 App 内目录充当来源。
    func testEmptyPickerSelectionReportsNoFilesWithoutFailures() async throws {
        let world = ImportTestHarness()
        let report = await world.engine.importFiles([])
        let acquireCalls = await world.source.acquireCalls
        let records = await world.records.items

        XCTAssertEqual(report.importedCount, 0)
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(report.summary, "没有可导入的文件")
        XCTAssertTrue(acquireCalls.isEmpty)
        XCTAssertTrue(records.isEmpty)
    }
}

// MARK: - 规则/文案单测

final class ImportPolicyTests: XCTestCase {
    func testSupportedFormatTableMatchesPlayableAndRejectsOldUndecodable() {
        XCTAssertEqual(LocalLibraryPolicies.Import.supportedExtensions.keys.sorted(),
                       ["aac", "flac", "m4a", "mp3", "wav"])
        XCTAssertEqual(LocalLibraryPolicies.Import.container(forFileName: "x.MP3"), .mp3)
        XCTAssertEqual(LocalLibraryPolicies.Import.container(forFileName: "x.aac"), .aac)
        XCTAssertNil(LocalLibraryPolicies.Import.container(forFileName: "x.ape"))
        XCTAssertNil(LocalLibraryPolicies.Import.container(forFileName: "x.ogg"))
        XCTAssertTrue(LocalLibraryPolicies.Import.unsupportedDetail(forFileName: "x.ogg").contains("不能播放"))
        XCTAssertTrue(LocalLibraryPolicies.Import.unsupportedDetail(forFileName: "x.ape").contains("不能播放"))
        for key in LocalLibraryPolicies.Import.supportedExtensions.values {
            XCTAssertTrue(StreamPolicies.playableContainers.contains(key),
                          "导入支持表必须落在可播容器内：\(key)")
        }
    }

    func testGrabBudgetAndConsecutiveMissingAbortMatchOldEvidence() {
        XCTAssertEqual(LocalLibraryPolicies.Import.grabBudget, 40)
        XCTAssertEqual(LocalLibraryPolicies.Import.consecutiveMissingAbort, 5)
        XCTAssertFalse(LocalLibraryPolicies.Import.shouldStopGrabbing(elapsed: 39.9, consecutiveMissing: 0))
        XCTAssertTrue(LocalLibraryPolicies.Import.shouldStopGrabbing(elapsed: 40, consecutiveMissing: 0))
        XCTAssertFalse(LocalLibraryPolicies.Import.shouldStopGrabbing(elapsed: 10, consecutiveMissing: 4))
        XCTAssertTrue(LocalLibraryPolicies.Import.shouldStopGrabbing(elapsed: 10, consecutiveMissing: 5))
    }

    func testPickerStagingCopyOnlyMatchesInboxAndTemporaryDirectory() {
        let docs = URL(fileURLWithPath: "/var/mobile/App/Documents", isDirectory: true)
        let tmp = URL(fileURLWithPath: "/var/mobile/App/tmp", isDirectory: true)
        XCTAssertTrue(LocalLibraryPolicies.Import.isPickerStagingCopy(
            docs.appendingPathComponent("Inbox/a.mp3"), documentsURL: docs, temporaryURL: tmp))
        XCTAssertTrue(LocalLibraryPolicies.Import.isPickerStagingCopy(
            tmp.appendingPathComponent("a.mp3"), documentsURL: docs, temporaryURL: tmp))
        XCTAssertFalse(LocalLibraryPolicies.Import.isPickerStagingCopy(
            docs.appendingPathComponent("Download_backup/a.mp3"), documentsURL: docs, temporaryURL: tmp))
        XCTAssertFalse(LocalLibraryPolicies.Import.isPickerStagingCopy(
            docs.appendingPathComponent("Download/Music/a.mp3"), documentsURL: docs, temporaryURL: tmp))
        XCTAssertFalse(LocalLibraryPolicies.Import.isPickerStagingCopy(
            URL(fileURLWithPath: "/var/mobile/App/tmp-evil/a.mp3"), documentsURL: docs, temporaryURL: tmp))
    }

    func testFileErrorRulesAndSingleFileLimit() {
        XCTAssertEqual(LocalLibraryPolicies.Import.maxFileBytes, 200 * 1024 * 1024)
        XCTAssertTrue(LocalLibraryPolicies.Import.isMissingFile(domain: "NSCocoaErrorDomain", code: 4))
        XCTAssertTrue(LocalLibraryPolicies.Import.isMissingFile(domain: "NSCocoaErrorDomain", code: 260))
        XCTAssertFalse(LocalLibraryPolicies.Import.isMissingFile(domain: "NSCocoaErrorDomain", code: 257))
        XCTAssertFalse(LocalLibraryPolicies.Import.isMissingFile(domain: "NSURLErrorDomain", code: 4))
        XCTAssertTrue(LocalLibraryPolicies.Import.isPermissionDenied(domain: "NSCocoaErrorDomain", code: 257))
        XCTAssertTrue(LocalLibraryPolicies.Import.isOutOfSpace(domain: "NSCocoaErrorDomain", code: 640))
    }

    func testFilenameFallback() {
        let normal = LocalLibraryPolicies.Import.parseFileName("周杰伦 - 晴天.mp3")
        XCTAssertEqual(normal.artist, "周杰伦")
        XCTAssertEqual(normal.title, "晴天")
        XCTAssertTrue(normal.guessed)

        let numbered = LocalLibraryPolicies.Import.parseFileName("01 - 周杰伦 - 晴天.flac")
        XCTAssertEqual(numbered.artist, "周杰伦")
        XCTAssertEqual(numbered.title, "晴天")

        let noArtist = LocalLibraryPolicies.Import.parseFileName("晴天.mp3")
        XCTAssertEqual(noArtist.title, "晴天")
        XCTAssertEqual(noArtist.artist, "")
    }

    func testDownloadBreadcrumbSingleGenerator() {
        XCTAssertEqual(DownloadBreadcrumb.text(isDefault: true, displayName: "JZ 音乐/Download/Music"),
                       "JZ 音乐 › Download/Music")
        XCTAssertEqual(DownloadBreadcrumb.text(isDefault: false, displayName: "我的歌"),
                       "保存位置 › 我的歌")
        let defaultLocation = DownloadSaveLocation(displayName: "JZ 音乐/Download/Music",
                                                   path: "Download/Music", isDefault: true)
        XCTAssertEqual(DownloadBreadcrumb.text(for: defaultLocation), "JZ 音乐 › Download/Music")
        let customLocation = DownloadSaveLocation(displayName: "我的歌", path: "/custom", isDefault: false)
        XCTAssertEqual(DownloadBreadcrumb.text(for: customLocation), "保存位置 › 我的歌")
        XCTAssertEqual(DownloadBreadcrumb.text(for: nil), "JZ 音乐 › Download/Music")
    }

    func testFailureGroupsAndSummary() {
        let entries = [
            LocalImportCopy.ImportFailureEntry(fileName: "a.ogg", reason: "unsupportedType", detail: "ogg 不能播放"),
            LocalImportCopy.ImportFailureEntry(fileName: "b.mp3", reason: "permissionDenied"),
            LocalImportCopy.ImportFailureEntry(fileName: "c.mp3", reason: "tempExpired")
        ]
        let groups = LocalImportCopy.failureGroups(entries)
        XCTAssertEqual(groups.map(\.id), ["unsupportedType", "permissionDenied", "tempExpired"])
        XCTAssertEqual(groups.first?.entries.count, 1)
        XCTAssertTrue(groups.first?.nextStep.contains("aac / flac / m4a / mp3 / wav") == true)

        let summary = LocalImportCopy.reportSummary(imported: 2, duplicates: 1, entries: entries,
                                                    cancelled: false, missedCount: 1, overflowCount: 4)
        XCTAssertTrue(summary.contains("导入 2 首"))
        XCTAssertTrue(summary.contains("跳过重复 1 首"))
        XCTAssertTrue(summary.contains("文件已不在原位置 1 首"))
        XCTAssertTrue(summary.contains("未处理 1 首"))
        XCTAssertTrue(summary.contains("超出上限 4 首"))
        XCTAssertTrue(summary.contains("失败 2 首"))

        let cancelled = LocalImportCopy.reportSummary(imported: 1, duplicates: 0, entries: [],
                                                      cancelled: true)
        XCTAssertEqual(cancelled, "已取消（导入完成 1 首）")

        XCTAssertTrue(LocalImportCopy.pickerFailureMessage(.unknown("import-picker-unavailable")).contains("选择器未配置"))
        XCTAssertTrue(LocalImportCopy.pickerFailureMessage(.unknown("import-picker-present-failed")).contains("被占用"))
        XCTAssertTrue(LocalImportCopy.supportedExtensionsText.contains("mp3"))
        XCTAssertFalse(LocalImportCopy.supportedExtensionsText.contains("ape"))
    }
}
