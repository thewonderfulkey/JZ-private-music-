import XCTest
import Foundation
import JZCore
@testable import JZDomain

// MARK: - 测试假件（T5 自带；不改共享 fakes）

actor PITestFiles: FileStore {
    private var storage: [String: Data] = [:]
    private var failingWrites: Set<String> = []
    private(set) var writtenPaths: [String] = []

    func seed(_ data: Data, at path: String) { storage[path] = data }
    func raw(_ path: String) -> Data? { storage[path] }
    func setFailingWrites(_ paths: Set<String>) { failingWrites = paths }
    func removeAll() { storage.removeAll() }

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        if failingWrites.contains(path) { throw AppFailure.diskFull }
        storage[path] = data
        writtenPaths.append(path)
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }
}

actor PITestLegacy: LegacyPlaylistReading {
    private let data: Data?
    private let failure: AppFailure?
    private(set) var reads = 0

    init(data: Data? = nil, failure: AppFailure? = nil) {
        self.data = data
        self.failure = failure
    }

    func legacyPlaylistData() async throws(AppFailure) -> Data? {
        reads += 1
        if let failure { throw failure }
        return data
    }
}

actor PITestAdapter: PlaylistImportAdapting {
    nonisolated let platform: MusicPlatform
    private var result: Result<PlaylistImportDraft, AppFailure>
    private var delay: Duration?
    private var steps: [PlaylistImportProgress]
    private(set) var requests: [PlaylistLink] = []

    init(platform: MusicPlatform, result: Result<PlaylistImportDraft, AppFailure>,
         delay: Duration? = nil, steps: [PlaylistImportProgress] = []) {
        self.platform = platform
        self.result = result
        self.delay = delay
        self.steps = steps
    }

    func setResult(_ result: Result<PlaylistImportDraft, AppFailure>) { self.result = result }
    func setDelay(_ delay: Duration?) { self.delay = delay }
    func setSteps(_ steps: [PlaylistImportProgress]) { self.steps = steps }

    func fetch(_ link: PlaylistLink, before deadline: Deadline,
               progress: @escaping @Sendable (PlaylistImportProgress) async -> Void)
        async -> Result<PlaylistImportDraft, AppFailure> {
        requests.append(link)
        for step in steps { await progress(step) }
        if let delay {
            do {
                try await Task.sleep(for: delay)
            } catch {
                return .failure(.cancelled)
            }
        }
        if Task.isCancelled { return .failure(.cancelled) }
        return result
    }
}

actor PITestTransport: HTTPTransport {
    private var stubs: [String: HTTPResponse] = [:]
    private var failure: AppFailure?
    private(set) var requests: [HTTPRequest] = []

    func stub(_ url: String, status: Int = 200, headers: [String: String] = [:],
              body: Data = Data(), finalURL: URL? = nil) {
        stubs[url] = HTTPResponse(status: status, headers: headers, body: body, finalURL: finalURL)
    }

    func setFailure(_ failure: AppFailure?) { self.failure = failure }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requests.append(request)
        if let failure { throw failure }
        guard let response = stubs[request.url.absoluteString] else {
            throw AppFailure.unknown("no-stub:\(request.url.absoluteString)")
        }
        return response
    }
}

final class PlaylistImportEngineTests: XCTestCase {
    private let storePath = "Data/ImportedPlaylists.json"
    private let legacyPath = "my_playlists.json"
    private let nowEpoch: TimeInterval = 1_700_000_000

    // MARK: 构造/辅助

    private func makeEngine(files: PITestFiles,
                            adapters: [any PlaylistImportAdapting],
                            transport: PITestTransport = PITestTransport(),
                            legacy: PITestLegacy? = nil,
                            budget: Duration = .seconds(5),
                            now: @escaping @Sendable () -> Date = { Date(timeIntervalSince1970: 1_700_000_000) })
        -> PlaylistImportEngine {
        PlaylistImportEngine(files: files, transport: transport, adapters: adapters,
                             legacy: legacy ?? PITestLegacy(), diagnostics: nil,
                             budget: budget, now: now)
    }

    private func track(_ raw: String, title: String? = nil, platform: MusicPlatform = .qq) -> Track {
        Track(platform: platform.rawValue, platformID: raw, name: title ?? "歌\(raw)", singer: "歌手",
              album: "专辑", duration: 200, picURL: "https://x.example/\(raw).jpg")
    }

    private func draft(_ platform: MusicPlatform = .qq, sourceID: String = "8887675900",
                       name: String = "2001-2010", creator: String = "Roma",
                       songs: [Track], reportedTotal: Int? = nil,
                       truncated: Bool = false) -> PlaylistImportDraft {
        PlaylistImportDraft(platform: platform, sourceID: sourceID, name: name, creator: creator,
                            coverURL: "https://x.example/cover.jpg", songs: songs,
                            reportedTotal: reportedTotal, truncated: truncated)
    }

    private func encoded<T: Encodable>(_ value: T) -> Data {
        do { return try JSONEncoder().encode(value) } catch {
            XCTFail("测试 JSON 编码失败：\(error)")
            return Data()
        }
    }

    private func save(_ list: [ImportedPlaylist], to files: PITestFiles) async {
        do {
            try await JSONFileStore(files: files).save(list, to: storePath)
        } catch {
            XCTFail("seed 新文件失败：\(error)")
        }
    }

    private func failure<T>(_ result: Result<T, AppFailure>) -> AppFailure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    private func failureCode<T>(_ result: Result<T, AppFailure>) -> String? {
        if case .failure(.unknown(let code)) = result { return code }
        return nil
    }

    private func waitUntil(_ condition: @escaping @Sendable () async -> Bool,
                           timeoutMs: Int = 3_000) async {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    private let qqLink = "https://y.qq.com/n/ryqq/playlist/8887675900"
    private let qqLinkB = "https://y.qq.com/n/ryqq/playlist/777"

    // MARK: - 旧歌单一次性迁移 / 时间归一化

    func testLegacyPlaylistsMigrateOnceAndNormalizeTimestamp() async {
        let files = PITestFiles()
        let old = ImportedPlaylist(
            platform: "netease", sourceID: "7547299268", name: "我喜欢的音乐",
            creator: "顺斌", cover: "https://x.example/cover.jpg",
            songs: [track("1", platform: .netease), track("2", platform: .netease)],
            importedAt: 780_000_000)
        let legacy = PITestLegacy(data: encoded([old]))
        let engine = makeEngine(files: files, adapters: [], legacy: legacy)
        await engine.start()

        let list = await engine.playlists()
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].name, "我喜欢的音乐")
        XCTAssertEqual(list[0].songs.count, 2)
        XCTAssertEqual(list[0].importedAt, 1_758_307_200, accuracy: 0.001,
                       "旧 2001 纪元秒 → Unix 秒")
        let readsAfterFirst = await legacy.reads
        XCTAssertEqual(readsAfterFirst, 1)
        let migratedRaw = await files.raw(storePath)
        XCTAssertNotNil(migratedRaw, "迁移写入 Data/ImportedPlaylists.json")

        // 第二次启动：新文件已存在 → 不重导旧文件。
        let engine2 = makeEngine(files: files, adapters: [], legacy: legacy)
        let list2 = await engine2.playlists()
        XCTAssertEqual(list2.count, 1)
        XCTAssertEqual(list2[0].importedAt, 1_758_307_200, accuracy: 0.001)
        let readsAfterSecond = await legacy.reads
        XCTAssertEqual(readsAfterSecond, 1, "Data 已存在不重导")
    }

    func testExistingNewDataWinsOverLegacy() async {
        let files = PITestFiles()
        let newData = ImportedPlaylist(platform: "qq", sourceID: "1", name: "新文件",
                                       creator: "", cover: nil,
                                       songs: [track("a")], importedAt: 1_700_000_000)
        await save([newData], to: files)
        let oldData = ImportedPlaylist(platform: "qq", sourceID: "2", name: "旧文件",
                                       creator: "", cover: nil,
                                       songs: [track("b")], importedAt: 780_000_000)
        let legacy = PITestLegacy(data: encoded([oldData]))
        let engine = makeEngine(files: files, adapters: [], legacy: legacy)
        let list = await engine.playlists()

        XCTAssertEqual(list.map(\.name), ["新文件"], "新文件存在时旧文件不参与")
        let reads = await legacy.reads
        XCTAssertEqual(reads, 0, "Data 已存在不重导")
    }

    func testCorruptNewDataDoesNotFallbackOrOverwriteAndBlocksWrites() async {
        let files = PITestFiles()
        await files.seed(Data("not-json".utf8), at: storePath)
        let oldData = ImportedPlaylist(platform: "qq", sourceID: "2", name: "旧文件",
                                       creator: "", cover: nil,
                                       songs: [track("b")], importedAt: 780_000_000)
        let legacy = PITestLegacy(data: encoded([oldData]))
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(songs: [track("1")])))
        let engine = makeEngine(files: files, adapters: [adapter], legacy: legacy)
        await engine.start()

        let startList = await engine.playlists()
        XCTAssertTrue(startList.isEmpty)
        let reads = await legacy.reads
        XCTAssertEqual(reads, 0, "坏的新文件也不回退旧源")
        let importFailure = failureCode(await engine.importLink(qqLink))
        XCTAssertEqual(importFailure, ImportFailureCode.storeUnreadable)
        let removeFailure = failureCode(await engine.remove(id: "qq_2"))
        XCTAssertEqual(removeFailure, ImportFailureCode.storeUnreadable)
        let removeAllFailure = failureCode(await engine.removeAll())
        XCTAssertEqual(removeAllFailure, ImportFailureCode.storeUnreadable)
        let rawAfter = await files.raw(storePath)
        XCTAssertEqual(rawAfter, Data("not-json".utf8), "不静默覆盖坏文件")
        let adapterRequests = await adapter.requests
        XCTAssertTrue(adapterRequests.isEmpty, "存储坏时不发网络请求")
    }

    func testCorruptLegacyDoesNotBlockNewImports() async {
        let files = PITestFiles()
        let legacy = PITestLegacy(data: Data("broken-old".utf8))
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(songs: [track("1")])))
        let engine = makeEngine(files: files, adapters: [adapter], legacy: legacy)
        let result = await engine.importLink(qqLink)
        guard case .success(let imported) = result else {
            return XCTFail("旧文件坏不应阻止新导入：\(result)")
        }
        XCTAssertEqual(imported.playlist.songs.count, 1)
        let list = await engine.playlists()
        XCTAssertEqual(list.count, 1)
    }

    // MARK: - 导入 / 去重 / 截断 / 替换

    func testFetchPublicDraftDoesNotWriteUserPlaylists() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(platform: .qq, result: .success(draft(
            songs: [track("a", title: "A"), track("b", title: "B")], reportedTotal: 2)))
        let engine = makeEngine(files: files, adapters: [adapter])

        let result = await engine.fetchPublicDraft(qqLink)
        guard case .success(let fetched) = result else {
            return XCTFail("只读取数失败：\(result)")
        }
        XCTAssertEqual(fetched.songs.map(\.platformID), ["a", "b"])
        let raw = await files.raw(storePath)
        XCTAssertNil(raw, "T80 只读取数不得写用户导入库 Data/ImportedPlaylists.json")
        let list = await engine.playlists()
        XCTAssertTrue(list.isEmpty)
        let requests = await adapter.requests
        XCTAssertEqual(requests.count, 1)

        // 只读取数结束不得残留 busy，可再次取数。
        let again = await engine.fetchPublicDraft(qqLink)
        guard case .success = again else {
            return XCTFail("只读取数后不应残留 busy：\(again)")
        }
    }

    func testImportDedupeReplaceAndPersistence() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(platform: .qq, result: .success(draft(
            songs: [track("a", title: "A"), track("a", title: "重复"), track("b", title: "B")],
            reportedTotal: 2)))
        let engine = makeEngine(files: files, adapters: [adapter])
        let first = await engine.importLink(qqLink)
        guard case .success(let imported) = first else { return XCTFail("首次导入失败：\(first)") }
        XCTAssertEqual(imported.playlist.id, "qq_8887675900")
        XCTAssertEqual(imported.playlist.songs.map(\.platformID), ["a", "b"], "同 TrackID 只留第一次")
        XCTAssertEqual(imported.playlist.importedAt, nowEpoch, accuracy: 0.001)
        XCTAssertEqual(imported.reportedTotal, 2)
        XCTAssertFalse(imported.truncated)
        let firstRaw = await files.raw(storePath)
        XCTAssertNotNil(firstRaw)

        // 重导同一歌单：替换、更新内容；不新增。
        await adapter.setResult(.success(draft(name: "新名字", songs: [track("c", title: "C")],
                                               reportedTotal: 1)))
        let second = await engine.importLink(qqLink)
        guard case .success(let replaced) = second else { return XCTFail("重导失败：\(second)") }
        XCTAssertEqual(replaced.playlist.name, "新名字")
        var list = await engine.playlists()
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].songs.map(\.platformID), ["c"])

        // 另一歌单：最新在前；同平台同 ID 仍在原位。
        await adapter.setResult(.success(draft(sourceID: "777", name: "另一张",
                                               songs: [track("d")], reportedTotal: 1)))
        _ = await engine.importLink(qqLinkB)
        list = await engine.playlists()
        XCTAssertEqual(list.map(\.id), ["qq_777", "qq_8887675900"])

        // 新引擎重载持久化结果一致（含 songs/importedAt）。
        let reloaded = makeEngine(files: files, adapters: [])
        let listAfterReload = await reloaded.playlists()
        XCTAssertEqual(listAfterReload.map(\.id), ["qq_777", "qq_8887675900"])
        XCTAssertEqual(listAfterReload.map(\.songs.count), [1, 1])
        XCTAssertEqual(listAfterReload[0].songs.first?.name, "歌d")
    }

    func testOver1000IsCappedAndReportedAsTruncated() async {
        let files = PITestFiles()
        let many = (0..<(ImportPolicies.maxSongs + 5)).map { track("id-\($0)") }
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(songs: many, reportedTotal: 1200)))
        let engine = makeEngine(files: files, adapters: [adapter])
        let result = await engine.importLink(qqLink)
        guard case .success(let imported) = result else { return XCTFail("截断导入失败：\(result)") }
        XCTAssertEqual(imported.playlist.songs.count, ImportPolicies.maxSongs)
        XCTAssertTrue(imported.truncated)
        XCTAssertEqual(imported.reportedTotal, 1200)
        XCTAssertEqual(PlaylistImportCopy.success(name: imported.playlist.name,
                                                  count: imported.importedCount,
                                                  reportedTotal: imported.reportedTotal,
                                                  truncated: imported.truncated),
                       "已导入《2001-2010》1000 首（歌单共 1200 首，只导入前 1000 首）")
    }

    func testAdapterFailureDoesNotWriteOrOverwrite() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(songs: [track("a")])))
        let engine = makeEngine(files: files, adapters: [adapter])
        guard case .success = await engine.importLink(qqLink) else { return XCTFail("首次导入失败") }
        let before = await files.raw(storePath)

        await adapter.setResult(.failure(.unknown(ImportFailureCode.rateLimited)))
        let failed = await engine.importLink(qqLink)
        XCTAssertEqual(failureCode(failed), ImportFailureCode.rateLimited)
        let after = await files.raw(storePath)
        XCTAssertEqual(after, before, "失败不写盘/不覆盖旧快照")
        let list = await engine.playlists()
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].songs.map(\.platformID), ["a"])
    }

    func testSaveFailureDoesNotReportSuccessOrMutate() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(songs: [track("a")])))
        let engine = makeEngine(files: files, adapters: [adapter])
        guard case .success = await engine.importLink(qqLink) else { return XCTFail("首次导入失败") }
        let before = await files.raw(storePath)

        await adapter.setResult(.success(draft(name: "写入失败", songs: [track("b")])))
        await files.setFailingWrites([storePath])
        let failed = await engine.importLink(qqLink)
        XCTAssertEqual(failure(failed), .diskFull, "写盘失败必须上抛，不假成功")
        let list = await engine.playlists()
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].name, "2001-2010", "内存保持旧状态")
        let rawAfterFailure = await files.raw(storePath)
        XCTAssertEqual(rawAfterFailure, before, "旧文件保持")

        // 删除同样不能假成功。
        let removeFailed = await engine.remove(id: "qq_8887675900")
        XCTAssertEqual(failure(removeFailed), .diskFull)
        let afterFailedRemove = await engine.playlists()
        XCTAssertEqual(afterFailedRemove.count, 1)

        await files.setFailingWrites([])
        let removed = await engine.remove(id: "qq_8887675900")
        if case .failure(let error) = removed { XCTFail("恢复写盘后删除应成功：\(error)") }
        let afterRemove = await engine.playlists()
        XCTAssertTrue(afterRemove.isEmpty)
    }

    func testUnsupportedPlatformAndUnrecognizedLink() async {
        let files = PITestFiles()
        let transport = PITestTransport()
        let engine = makeEngine(files: files, adapters: [], transport: transport)
        let unsupported = failureCode(await engine.importLink(qqLink))
        XCTAssertEqual(unsupported, ImportFailureCode.platformUnsupported)
        let garbage = failureCode(await engine.importLink("今天天气不错"))
        XCTAssertEqual(garbage, ImportFailureCode.linkUnrecognized)
        let songPage = failureCode(await engine.importLink("https://music.163.com/song?id=1"))
        XCTAssertEqual(songPage, ImportFailureCode.linkUnrecognized)
        let blank = failureCode(await engine.importLink("   "))
        XCTAssertEqual(blank, ImportFailureCode.linkUnrecognized)
        let requests = await transport.requests
        XCTAssertTrue(requests.isEmpty, "未识别/缺适配器不发请求")
        let raw = await files.raw(storePath)
        XCTAssertNil(raw)
    }

    // MARK: - busy / cancel

    func testBusyThenCancelDoesNotWriteAndAllowsNextImport() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(songs: [track("a")])),
                                    delay: .seconds(2))
        let engine = makeEngine(files: files, adapters: [adapter])
        let link = qqLink
        let first = Task { await engine.importLink(link) }
        await waitUntil { await adapter.requests.count == 1 }

        let busyImport = failureCode(await engine.importLink(qqLink))
        XCTAssertEqual(busyImport, ImportFailureCode.busy)
        let busyRemove = failureCode(await engine.remove(id: "qq_8887675900"))
        XCTAssertEqual(busyRemove, ImportFailureCode.busy)
        let busyRemoveAll = failureCode(await engine.removeAll())
        XCTAssertEqual(busyRemoveAll, ImportFailureCode.busy)

        await engine.cancelImport()
        let cancelled = await first.value
        XCTAssertEqual(failure(cancelled), .cancelled, "取消不落盘、不报成功")
        let rawAfterCancel = await files.raw(storePath)
        XCTAssertNil(rawAfterCancel)
        let listAfterCancel = await engine.playlists()
        XCTAssertTrue(listAfterCancel.isEmpty)

        await adapter.setDelay(nil)
        let retry = await engine.importLink(qqLink)
        guard case .success(let imported) = retry else { return XCTFail("取消后应可再次导入：\(retry)") }
        XCTAssertEqual(imported.playlist.songs.count, 1)
    }

    // MARK: - 短链展开 / 403/429 停 / 最终 host 校验

    func testShortLinkExpandsViaFinalURLForAllThreeHosts() async {
        // QQ c6 → y.qq.com/n/ryqq/playlist/<id>
        let qqShort = "https://c6.y.qq.com/base/fcgi-bin/u?__=abcdEF"
        let qqURL = PlaylistLinkRules.shortLinkURL(from: qqShort)!
        let qqTransport = PITestTransport()
        await qqTransport.stub(qqURL.absoluteString,
                               finalURL: URL(string: "https://y.qq.com/n/ryqq/playlist/8887675900")!)
        let qqAdapter = PITestAdapter(platform: .qq, result: .success(draft(songs: [track("a")])))
        let qqEngine = makeEngine(files: PITestFiles(), adapters: [qqAdapter], transport: qqTransport)
        guard case .success(let qqResult) = await qqEngine.importLink("【QQ音乐】2001-2010 \(qqShort) 复制打开") else {
            return XCTFail("QQ 短链导入失败")
        }
        XCTAssertEqual(qqResult.playlist.id, "qq_8887675900")
        let qqAdapterRequests = await qqAdapter.requests
        XCTAssertEqual(qqAdapterRequests, [PlaylistLink(platform: .qq, sourceID: "8887675900")])
        let qqTransportCount = await qqTransport.requests.count
        XCTAssertEqual(qqTransportCount, 1)

        // QQ 短链落地 `i.y.qq.com/.../taoge.html?id=`（QQ App 分享链真实落地）：同样识别为歌单。
        let qqTaogeShort = "https://c6.y.qq.com/base/fcgi-bin/u?__=taogeEF"
        let qqTaogeURL = PlaylistLinkRules.shortLinkURL(from: qqTaogeShort)!
        let qqTaogeTransport = PITestTransport()
        await qqTaogeTransport.stub(
            qqTaogeURL.absoluteString,
            finalURL: URL(string: "https://i.y.qq.com/n2/m/share/details/taoge.html?id=8887675900&ADTAG=wxfshare")!)
        let qqTaogeAdapter = PITestAdapter(platform: .qq, result: .success(draft(songs: [track("a")])))
        let qqTaogeEngine = makeEngine(files: PITestFiles(), adapters: [qqTaogeAdapter], transport: qqTaogeTransport)
        guard case .success(let qqTaogeResult) = await qqTaogeEngine.importLink("【QQ音乐】2001-2010 \(qqTaogeShort) 复制打开") else {
            return XCTFail("QQ taoge 短链导入失败")
        }
        XCTAssertEqual(qqTaogeResult.playlist.id, "qq_8887675900")
        let qqTaogeRequests = await qqTaogeAdapter.requests
        XCTAssertEqual(qqTaogeRequests, [PlaylistLink(platform: .qq, sourceID: "8887675900")])

        // 网易 163cn → y.music.163.com/m/playlist?id=...
        let neShort = "https://163cn.tv/abc123"
        let neURL = PlaylistLinkRules.shortLinkURL(from: neShort)!
        let neTransport = PITestTransport()
        await neTransport.stub(neURL.absoluteString,
                               finalURL: URL(string: "https://y.music.163.com/m/playlist?id=3778678&userid=1")!)
        let neAdapter = PITestAdapter(platform: .netease,
                                      result: .success(draft(.netease, sourceID: "3778678",
                                                             songs: [track("1", platform: .netease)])))
        let neEngine = makeEngine(files: PITestFiles(), adapters: [neAdapter], transport: neTransport)
        guard case .success(let neResult) = await neEngine.importLink("分享歌单: 我喜欢的音乐 \(neShort)") else {
            return XCTFail("网易短链导入失败")
        }
        XCTAssertEqual(neResult.playlist.id, "netease_3778678")

        // 酷狗 t1 → m.kugou.com/songlist/gcid_.../（适配器负责归一数字，假适配器只验证收到 gcid）
        let kgShort = "https://t1.kugou.com/xyz"
        let kgURL = PlaylistLinkRules.shortLinkURL(from: kgShort)!
        let kgTransport = PITestTransport()
        await kgTransport.stub(kgURL.absoluteString,
                               finalURL: URL(string: "https://m.kugou.com/songlist/gcid_3z9vj1svz2yz0c4/")!)
        let kgAdapter = PITestAdapter(platform: .kugou,
                                      result: .success(draft(.kugou, sourceID: "5988470",
                                                             songs: [track("h", platform: .kugou)])))
        let kgEngine = makeEngine(files: PITestFiles(), adapters: [kgAdapter], transport: kgTransport)
        guard case .success = await kgEngine.importLink("酷狗分享 \(kgShort)") else {
            return XCTFail("酷狗短链导入失败")
        }
        let kgAdapterRequests = await kgAdapter.requests
        XCTAssertEqual(kgAdapterRequests, [PlaylistLink(platform: .kugou, sourceID: "gcid_3z9vj1svz2yz0c4")])
    }

    func testShortLink302LocationHeaderWithoutFinalURL() async {
        let short = "https://c6.y.qq.com/base/fcgi-bin/u?__=loc"
        let url = PlaylistLinkRules.shortLinkURL(from: short)!
        let transport = PITestTransport()
        await transport.stub(url.absoluteString, status: 302,
                             headers: ["Location": "https://y.qq.com/n/ryqq/playlist/777"])
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(sourceID: "777", songs: [track("a")])))
        let engine = makeEngine(files: PITestFiles(), adapters: [adapter], transport: transport)
        guard case .success(let result) = await engine.importLink(short) else {
            return XCTFail("302 Location 短链失败")
        }
        XCTAssertEqual(result.playlist.sourceID, "777")
        let adapterRequests = await adapter.requests
        XCTAssertEqual(adapterRequests.map(\.sourceID), ["777"])
        let transportCount = await transport.requests.count
        XCTAssertEqual(transportCount, 1, "Location 直接识别，不二次请求")
    }

    func testShortLinkRejectsBadFinalHostOrSongPage() async {
        let cases: [(String, String, MusicPlatform, Result<PlaylistImportDraft, AppFailure>)] = [
            ("https://163cn.tv/bad1", "https://evil.example/m/playlist?id=1", .netease,
             .success(draft(.netease, sourceID: "1", songs: [track("1", platform: .netease)]))),
            ("https://163cn.tv/bad2", "https://music.163.com/song?id=1", .netease,
             .success(draft(.netease, sourceID: "1", songs: [track("1", platform: .netease)]))),
            ("https://163cn.tv/bad3", "http://y.music.163.com/m/playlist?id=1", .netease,
             .success(draft(.netease, sourceID: "1", songs: [track("1", platform: .netease)]))),
        ]
        for (short, final, platform, result) in cases {
            let shortURL = PlaylistLinkRules.shortLinkURL(from: short)!
            let transport = PITestTransport()
            await transport.stub(shortURL.absoluteString, finalURL: URL(string: final)!)
            let adapter = PITestAdapter(platform: platform, result: result)
            let engine = makeEngine(files: PITestFiles(), adapters: [adapter], transport: transport)
            let code = failureCode(await engine.importLink(short))
            XCTAssertEqual(code, ImportFailureCode.shortLinkUnresolved, "final=\(final)")
            let adapterRequests = await adapter.requests
            XCTAssertTrue(adapterRequests.isEmpty, "非法落地不调适配器：\(final)")
            let requestCount = await transport.requests.count
            XCTAssertEqual(requestCount, 1, "只请求短链 1 次：\(final)")
        }
    }

    func testShortLink403And429StopImmediatelyWithoutRetry() async {
        for status in [403, 429] {
            let short = "https://c6.y.qq.com/base/fcgi-bin/u?__=rate\(status)"
            let url = PlaylistLinkRules.shortLinkURL(from: short)!
            let transport = PITestTransport()
            await transport.stub(url.absoluteString, status: status)
            let adapter = PITestAdapter(platform: .qq, result: .success(draft(songs: [track("a")])))
            let engine = makeEngine(files: PITestFiles(), adapters: [adapter], transport: transport)
            let code = failureCode(await engine.importLink(short))
            XCTAssertEqual(code, ImportFailureCode.rateLimited)
            let requestCount = await transport.requests.count
            XCTAssertEqual(requestCount, 1, "403/429 不重试")
            let adapterRequests = await adapter.requests
            XCTAssertTrue(adapterRequests.isEmpty)
        }
    }

    func testShortLink500IsHTTPStatusNoRetry() async {
        let short = "https://163cn.tv/s500"
        let url = PlaylistLinkRules.shortLinkURL(from: short)!
        let transport = PITestTransport()
        await transport.stub(url.absoluteString, status: 500)
        let adapter = PITestAdapter(platform: .netease,
                                    result: .success(draft(.netease, sourceID: "1",
                                                           songs: [track("1", platform: .netease)])))
        let engine = makeEngine(files: PITestFiles(), adapters: [adapter], transport: transport)
        let failed = await engine.importLink(short)
        XCTAssertEqual(failure(failed), .httpStatus(500))
        let requestCount = await transport.requests.count
        XCTAssertEqual(requestCount, 1)
        let adapterRequests = await adapter.requests
        XCTAssertTrue(adapterRequests.isEmpty)
    }

    // MARK: - 进度 / updates / 删除清空

    func testProgressAndUpdatesEmitInOrder() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(
            platform: .qq,
            result: .success(draft(songs: [track("a"), track("b"), track("c")], reportedTotal: 3)),
            steps: [PlaylistImportProgress(stage: .fetchingTracks, platform: .qq,
                                           loaded: 2, expected: 3)])
        let engine = makeEngine(files: files, adapters: [adapter])

        let updates = await engine.updates()
        let updatesTask = Task { () -> [[ImportedPlaylist]] in
            var values: [[ImportedPlaylist]] = []
            for await value in updates {
                values.append(value)
                if values.count == 2 { break }
            }
            return values
        }
        let progress = await engine.importProgress()
        let progressTask = Task { () -> [PlaylistImportProgress] in
            var values: [PlaylistImportProgress] = []
            for await value in progress {
                values.append(value)
                if value.stage == .saving { break }
            }
            return values
        }

        let result = await engine.importLink(qqLink)
        guard case .success = result else { return XCTFail("导入失败：\(result)") }
        let updateValues = await updatesTask.value
        let progressValues = await progressTask.value

        XCTAssertEqual(updateValues.count, 2)
        XCTAssertTrue(updateValues[0].isEmpty, "订阅先收到当前值（空）")
        XCTAssertEqual(updateValues[1].map(\.id), ["qq_8887675900"])

        let stages = progressValues.map(\.stage)
        XCTAssertEqual(stages.first, .resolvingLink)
        XCTAssertTrue(stages.contains(.fetchingMetadata))
        XCTAssertTrue(stages.contains(.fetchingTracks))
        XCTAssertEqual(stages.last, .saving)
        XCTAssertTrue(progressValues.contains {
            $0.stage == .fetchingTracks && $0.loaded == 2 && $0.expected == 3
        })
    }

    func testRemoveAndRemoveAll() async {
        let files = PITestFiles()
        let adapter = PITestAdapter(platform: .qq,
                                    result: .success(draft(sourceID: "1", songs: [track("a")])))
        let engine = makeEngine(files: files, adapters: [adapter])
        _ = await engine.importLink(qqLink)
        await adapter.setResult(.success(draft(sourceID: "2", songs: [track("b")])))
        _ = await engine.importLink(qqLinkB)
        let initial = await engine.playlists()
        XCTAssertEqual(initial.map(\.id), ["qq_2", "qq_1"])

        if case .failure(let error) = await engine.remove(id: "qq_missing") {
            XCTFail("不存在的 ID 幂等成功：\(error)")
        }
        let afterMissingRemove = await engine.playlists()
        XCTAssertEqual(afterMissingRemove.map(\.id), ["qq_2", "qq_1"])

        if case .failure(let error) = await engine.remove(id: "qq_1") {
            XCTFail("删除已存在失败：\(error)")
        }
        let afterRemove = await engine.playlists()
        XCTAssertEqual(afterRemove.map(\.id), ["qq_2"])
        let reloaded = makeEngine(files: files, adapters: [])
        let reloadedList = await reloaded.playlists()
        XCTAssertEqual(reloadedList.map(\.id), ["qq_2"])

        if case .failure(let error) = await engine.removeAll() {
            XCTFail("清空失败：\(error)")
        }
        let afterClear = await engine.playlists()
        XCTAssertTrue(afterClear.isEmpty)
        let reloaded2 = makeEngine(files: files, adapters: [])
        let reloadedEmpty = await reloaded2.playlists()
        XCTAssertTrue(reloadedEmpty.isEmpty, "清空落盘")
    }
}
