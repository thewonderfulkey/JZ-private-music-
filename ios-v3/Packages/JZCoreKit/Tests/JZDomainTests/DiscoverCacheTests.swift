import XCTest
import JZCore
@testable import JZDomain

// MARK: - B 线共享假件 / 夹具（DiscoverCache / Repository / FeedEngine 三个测试文件共用）

final class DiscoverTestDiagnostics: DiagnosticsPort, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        stored.append(event)
        lock.unlock()
    }

    var events: [String] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func contains(_ fragment: String) -> Bool {
        events.contains { $0.contains(fragment) }
    }
}

final class DiscoverMemoryBacking: DiscoverCacheBacking, @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: Data]
    private var writeFailure: AppFailure?
    private var writeCalls = 0

    init(files: [String: Data] = [:]) {
        self.files = files
    }

    func readSync(_ fileName: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return files[fileName]
    }

    func write(_ data: Data, fileName: String) async throws(AppFailure) {
        try writeLocked(data, fileName: fileName)
    }

    func remove(fileName: String) async {
        removeLocked(fileName: fileName)
    }

    private func writeLocked(_ data: Data, fileName: String) throws(AppFailure) {
        lock.lock()
        defer { lock.unlock() }
        writeCalls += 1
        if let writeFailure { throw writeFailure }
        files[fileName] = data
    }

    private func removeLocked(fileName: String) {
        lock.lock()
        files[fileName] = nil
        lock.unlock()
    }

    func listFileNames() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(files.keys)
    }

    func seed(_ data: Data, fileName: String) {
        lock.lock()
        files[fileName] = data
        lock.unlock()
    }

    func storedData(_ fileName: String) -> Data? { readSync(fileName) }
    func setWriteFailure(_ failure: AppFailure?) {
        lock.lock()
        writeFailure = failure
        lock.unlock()
    }

    var fileNames: Set<String> { Set(listFileNames()) }
    var writeCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return writeCalls
    }
}

final class DiscoverTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ date: Date) {
        self.value = date
    }

    var now: Date {
        get {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        set {
            lock.lock()
            value = newValue
            lock.unlock()
        }
    }
}

func discoverTestCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")
        ?? TimeZone(secondsFromGMT: 8 * 3600)
        ?? TimeZone.current
    return calendar
}

func discoverTestDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0,
                      second: Int = 0, calendar: Calendar = discoverTestCalendar()) -> Date {
    let components = DateComponents(calendar: calendar, timeZone: calendar.timeZone,
                                    year: year, month: month, day: day,
                                    hour: hour, minute: minute, second: second)
    return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
}

func discoverTestTrack(_ index: Int, platform: MusicPlatform = .kuwo) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: "\(platform.rawValue)-\(index)"),
                   title: "测试歌 \(index)", artists: ["测试歌手 \(index)"], album: "测试专辑",
                   duration: 200, coverURL: nil, platform: platform)
}

func discoverTestArtistsPage(count: Int = 3) -> ArtistPage {
    let items = (0 ..< count).map { index in
        ArtistSummary(id: "artist-\(index)", name: "测试歌手 \(index)", alias: nil,
                      avatarURL: "https://img.example/artist-\(index).jpg",
                      fans: 1000 + index, songCount: 10 + index, albumCount: 2)
    }
    return ArtistPage(total: count, items: items)
}

func discoverTestKuwoChartPage(count: Int = 3,
                               publishedDate: String? = "2026-12-15") -> KuwoChartPage {
    KuwoChartPage(publishedDate: publishedDate,
                  songs: (0 ..< count).map { discoverTestTrack($0) })
}

func discoverTestLatestReleases(count: Int = 3) -> [DiscoverRelease] {
    (0 ..< count).map { DiscoverRelease(track: discoverTestTrack($0), releaseDate: "2026-12-14") }
}

func discoverTestSquarePage(count: Int = 2, total: Int = 2, offset: Int = 0) -> PlaylistSquarePage {
    let items = (0 ..< count).map { index in
        PlaylistSummary(id: "square-\(offset + index)", name: "测试歌单 \(offset + index)",
                        coverURL: "https://img.example/square-\(offset + index).jpg",
                        creator: "测试用户", songCount: 30, playCount: 1000 + index)
    }
    return PlaylistSquarePage(total: total, items: items)
}

func discoverTestPlaylistDetail(id: String = "123", songCount: Int = 3) -> KuwoPlaylistDetail {
    KuwoPlaylistDetail(id: id, name: "测试歌单", coverURL: "https://img.example/cover.jpg",
                       creator: "测试用户", totalSongCount: songCount + 10, playCount: 8888,
                       songs: (0 ..< songCount).map { discoverTestTrack($0) })
}

func discoverTestArtistSongs(artistID: String = "42", count: Int = 2) -> ArtistSongPage {
    ArtistSongPage(total: count, items: (0 ..< count).map { discoverTestTrack($0) })
}

/// S1 已实现 section 的载荷夹具；未实现 section（banner/myPlaylists/neteaseHot/bilibiliChart）返回 nil。
func discoverTestContent(_ id: DiscoverSectionID, count: Int = 2) -> DiscoverSectionContent? {
    switch id {
    case .artists:
        return .artists(discoverTestArtistsPage(count: count))
    case .recentPlays:
        return .recentPlays((0 ..< count).map { discoverTestTrack($0) })
    case .newReleases:
        return .newReleases(discoverTestLatestReleases(count: count))
    case .kuwoHot:
        return .kuwoHot(discoverTestKuwoChartPage(count: count))
    case .playlistSquare:
        return .playlistSquare(discoverTestSquarePage(count: count, total: count))
    case .banner, .myPlaylists, .neteaseHot, .bilibiliChart:
        return nil
    }
}

/// 把信封 JSON 里的 `schema` 改成指定值（用于测「拒 schema > current」）。
func discoverTestReplacingSchema(_ data: Data, with schema: Int) -> Data {
    do {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return Data()
        }
        object["schema"] = schema
        return try JSONSerialization.data(withJSONObject: object)
    } catch {
        return Data()
    }
}

// MARK: - DiscoverCacheTests（缓存键 / 信封 / 损坏降级 / 写失败 / prime）

final class DiscoverCacheTests: XCTestCase {
    private let day = LocalDay(raw: "2026-12-15")
    private let oldDay = LocalDay(raw: "2026-12-14")
    private let savedAt = discoverTestDate(2026, 12, 15, hour: 12, minute: 30, second: 0)

    private func fixedCodec(_ backing: DiscoverMemoryBacking,
                            _ diagnostics: DiscoverTestDiagnostics) -> DiscoverCacheCodec {
        DiscoverCacheCodec(backing: backing, diagnostics: diagnostics, now: { [savedAt] in savedAt })
    }

    func testCacheKeyFileNamesMatchPlan() {
        // section 键
        XCTAssertEqual(DiscoverCacheKey.section(.artists).fileName, "section-artists.json")
        XCTAssertEqual(DiscoverCacheKey.section(.recentPlays).fileName, "section-recentPlays.json")
        XCTAssertEqual(DiscoverCacheKey.section(.newReleases).fileName, "section-newReleases.json")
        XCTAssertEqual(DiscoverCacheKey.section(.kuwoHot).fileName, "section-kuwoHot.json")
        XCTAssertEqual(DiscoverCacheKey.section(.playlistSquare).fileName,
                       "section-playlistSquare.json")
        // 广场：hot p1 复用 section-playlistSquare；new p1 独立；p≥2 分页键
        XCTAssertEqual(DiscoverCacheKey.squarePage(.hot, page: 1).fileName,
                       DiscoverCacheKey.section(.playlistSquare).fileName,
                       "hot p1 必须复用 section-playlistSquare（与首页模块同一份缓存）")
        XCTAssertEqual(DiscoverCacheKey.squarePage(.new, page: 1).fileName, "square-new-p1.json")
        XCTAssertEqual(DiscoverCacheKey.squarePage(.hot, page: 2).fileName, "square-hot-p2.json")
        XCTAssertEqual(DiscoverCacheKey.squarePage(.new, page: 3).fileName, "square-new-p3.json")
        // 详情键 / 歌手键
        XCTAssertEqual(DiscoverCacheKey.playlistDetail("123456").fileName, "playlist-123456.json")
        XCTAssertEqual(DiscoverCacheKey.playlistDetail("12/34").fileName, "playlist-12_34.json")
        XCTAssertEqual(DiscoverCacheKey.playlistDetail("  ").fileName, "playlist-x.json")
        XCTAssertEqual(DiscoverCacheKey.artistDirectory(category: 0, prefix: "", page: 1).fileName,
                       "artists-all-hot-p1.json")
        XCTAssertEqual(DiscoverCacheKey.artistDirectory(category: 11, prefix: "热门", page: 1).fileName,
                       "artists-11-hot-p1.json")
        XCTAssertEqual(DiscoverCacheKey.artistDirectory(category: 11, prefix: "A", page: 1).fileName,
                       "artists-11-A-p1.json")
        XCTAssertEqual(DiscoverCacheKey.artistDirectory(category: 4, prefix: "Z", page: 2).fileName,
                       "artists-4-Z-p2.json")
        XCTAssertEqual(DiscoverCacheKey.artistSongs(artistID: "42", page: 1).fileName,
                       "artist-42-p1.json")
        XCTAssertEqual(DiscoverCacheKey.artistSongs(artistID: "42", page: 2).fileName,
                       "artist-42-p2.json")
        XCTAssertEqual(DiscoverCacheKey.artistSongs(artistID: "a/b", page: 1).fileName,
                       "artist-a_b-p1.json")

        // 大小上限：section 级（含 hot p1）用 section 上限，其余用详情上限
        XCTAssertTrue(DiscoverCacheKey.section(.kuwoHot).isSection)
        XCTAssertTrue(DiscoverCacheKey.squarePage(.hot, page: 1).isSection)
        XCTAssertFalse(DiscoverCacheKey.squarePage(.new, page: 1).isSection)
        XCTAssertEqual(DiscoverCacheKey.section(.kuwoHot).maxBytes,
                       DiscoverCacheLocation.maxSectionFileBytes)
        XCTAssertEqual(DiscoverCacheKey.squarePage(.hot, page: 1).maxBytes,
                       DiscoverCacheLocation.maxSectionFileBytes)
        XCTAssertEqual(DiscoverCacheKey.squarePage(.new, page: 1).maxBytes,
                       DiscoverCacheLocation.maxDetailFileBytes)
        XCTAssertEqual(DiscoverCacheKey.playlistDetail("1").maxBytes,
                       DiscoverCacheLocation.maxDetailFileBytes)
        XCTAssertEqual(DiscoverCacheKey.artistDirectory(category: 0, prefix: "", page: 1).maxBytes,
                       DiscoverCacheLocation.maxDetailFileBytes)
        XCTAssertEqual(DiscoverCacheKey.artistSongs(artistID: "1", page: 1).maxBytes,
                       DiscoverCacheLocation.maxDetailFileBytes)
    }

    func testEnvelopeRoundTripWithDiscoverCacheEnvelope() throws {
        let content = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 2))
        let data = try XCTUnwrap(DiscoverCacheCodec.encode(content, day: day, savedAt: savedAt))
        let decoded = try XCTUnwrap(
            DiscoverCacheCodec.decode(DiscoverSectionContent.self, from: data))
        XCTAssertEqual(decoded.schema, DiscoverCacheEnvelope<DiscoverSectionContent>.currentSchema)
        XCTAssertEqual(decoded.day, day)
        XCTAssertEqual(decoded.savedAt.timeIntervalSince1970, savedAt.timeIntervalSince1970,
                       accuracy: 0.001, "savedAt 必须往返一致")
        XCTAssertEqual(decoded.payload, content)
        XCTAssertEqual(decoded.payload.sectionID, .kuwoHot)

        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains("\"day\":\"2026-12-15\""), "day 以本地日字符串落盘")
        XCTAssertTrue(json.contains("\"kind\":\"kuwoHot\""), "section 载荷带 kind 便于证据核对")
        XCTAssertTrue(json.contains("\"schema\":1"))

        // 详情载荷同样走 DiscoverCacheEnvelope
        let detail = discoverTestPlaylistDetail(id: "9988")
        let detailData = try XCTUnwrap(DiscoverCacheCodec.encode(detail, day: day, savedAt: savedAt))
        let detailDecoded = try XCTUnwrap(
            DiscoverCacheCodec.decode(KuwoPlaylistDetail.self, from: detailData))
        XCTAssertEqual(detailDecoded.day, day)
        XCTAssertEqual(detailDecoded.payload, detail)
    }

    func testPlaylistDetailKeyDay() async throws {
        let backing = DiscoverMemoryBacking()
        let diagnostics = DiscoverTestDiagnostics()
        let codec = fixedCodec(backing, diagnostics)
        let detail = discoverTestPlaylistDetail(id: "653", songCount: 2)
        let key = DiscoverCacheKey.playlistDetail("653")

        XCTAssertEqual(key.fileName, "playlist-653.json")
        XCTAssertFalse(key.fileName.contains(day.raw), "文件名不带 day；day 在信封里")

        let written = await codec.write(detail, key: key, day: day)
        XCTAssertTrue(written)
        let first = try XCTUnwrap(codec.read(KuwoPlaylistDetail.self, key: key))
        XCTAssertEqual(first.day, day)
        XCTAssertEqual(first.payload, detail)
        XCTAssertEqual(first.payload.id, "653")

        // 跨日覆盖同一文件：day 更新、内容更新、仍只有一个文件
        let nextDay = LocalDay(raw: "2026-12-16")
        let updated = discoverTestPlaylistDetail(id: "653", songCount: 4)
        let rewritten = await codec.write(updated, key: key, day: nextDay)
        XCTAssertTrue(rewritten)
        let second = try XCTUnwrap(codec.read(KuwoPlaylistDetail.self, key: key))
        XCTAssertEqual(second.day, nextDay)
        XCTAssertEqual(second.payload, updated)
        XCTAssertEqual(backing.fileNames, ["playlist-653.json"])

        // 不同歌单各自一个文件
        XCTAssertNotEqual(DiscoverCacheKey.playlistDetail("654").fileName, key.fileName)
        let other = await codec.write(discoverTestPlaylistDetail(id: "654"), key: .playlistDetail("654"),
                                      day: day)
        XCTAssertTrue(other)
        XCTAssertEqual(backing.fileNames, ["playlist-653.json", "playlist-654.json"])
    }

    func testDecodeRejectsNewerSchemaCorruptionAndSizeCap() throws {
        let content = DiscoverSectionContent.artists(discoverTestArtistsPage(count: 2))
        let data = try XCTUnwrap(DiscoverCacheCodec.encode(content, day: day, savedAt: savedAt))

        // schema > current 拒（旧版本写到更新的 schema）
        let newer = discoverTestReplacingSchema(data, with: DiscoverCacheEnvelope<DiscoverSectionContent>.currentSchema + 1)
        XCTAssertNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self, from: newer),
                     "schema 比当前新 → miss")
        // schema 0/负数按损坏拒
        XCTAssertNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self,
                                                from: discoverTestReplacingSchema(data, with: 0)))
        XCTAssertNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self,
                                                from: discoverTestReplacingSchema(data, with: -1)))

        // 损坏数据：非 JSON / 截断 / 错类型
        XCTAssertNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self,
                                                from: Data("not-json".utf8)))
        XCTAssertNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self,
                                                from: data.prefix(data.count / 2)))
        XCTAssertNil(DiscoverCacheCodec.decode(KuwoPlaylistDetail.self, from: data),
                     "payload 类型不符 → miss")

        // 大小闸：恰好等于上限可解，小 1 字节即 miss
        XCTAssertNotNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self, from: data,
                                                  maxBytes: data.count))
        XCTAssertNil(DiscoverCacheCodec.decode(DiscoverSectionContent.self, from: data,
                                               maxBytes: data.count - 1))
    }

    func testReadTreatsCorruptOversizeAsMissAndUsesKeyLimit() async throws {
        let backing = DiscoverMemoryBacking()
        let diagnostics = DiscoverTestDiagnostics()
        let codec = fixedCodec(backing, diagnostics)

        backing.seed(Data("garbage".utf8), fileName: "section-kuwoHot.json")
        backing.seed(Data(repeating: 0x20, count: DiscoverCacheLocation.maxSectionFileBytes + 1),
                     fileName: "section-artists.json")
        backing.seed(Data(repeating: 0x20, count: DiscoverCacheLocation.maxDetailFileBytes + 1),
                     fileName: "playlist-123.json")
        backing.seed(Data(repeating: 0x20, count: DiscoverCacheLocation.maxDetailFileBytes + 1),
                     fileName: "square-new-p1.json")

        XCTAssertNil(codec.read(DiscoverSectionContent.self, key: .section(.kuwoHot)),
                     "损坏 JSON 按 miss，不崩")
        XCTAssertTrue(diagnostics.contains("decode-failed section-kuwoHot.json"))
        XCTAssertNil(codec.read(DiscoverSectionContent.self, key: .section(.artists)),
                     "section 文件超过 maxSectionFileBytes 按 miss")
        XCTAssertTrue(diagnostics.contains("oversize section-artists.json"))
        XCTAssertNil(codec.read(KuwoPlaylistDetail.self, key: .playlistDetail("123")),
                     "详情文件超过 maxDetailFileBytes 按 miss")
        XCTAssertTrue(diagnostics.contains("oversize playlist-123.json"))
        XCTAssertNil(codec.read(PlaylistSquarePage.self, key: .squarePage(.new, page: 1)))
        XCTAssertTrue(diagnostics.contains("oversize square-new-p1.json"))

        // 缺文件是普通 miss，不记诊断
        let before = diagnostics.events.count
        XCTAssertNil(codec.read(DiscoverSectionContent.self, key: .section(.newReleases)))
        XCTAssertEqual(diagnostics.events.count, before, "普通 miss 不刷诊断")

        // 写有效数据后（覆盖损坏文件）即可读回
        let content = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 2))
        let written = await codec.write(content, key: .section(.kuwoHot), day: day)
        XCTAssertTrue(written)
        let read = try XCTUnwrap(codec.read(DiscoverSectionContent.self, key: .section(.kuwoHot)))
        XCTAssertEqual(read.day, day)
        XCTAssertEqual(read.payload, content)

        let detail = discoverTestPlaylistDetail(id: "123", songCount: 2)
        let detailWritten = await codec.write(detail, key: .playlistDetail("123"), day: day)
        XCTAssertTrue(detailWritten)
        let readDetail = try XCTUnwrap(codec.read(KuwoPlaylistDetail.self, key: .playlistDetail("123")))
        XCTAssertEqual(readDetail.day, day)
        XCTAssertEqual(readDetail.payload, detail)
    }

    func testWriteFailureAndOversizeRecordDiagnosticsWithoutThrowing() async {
        let backing = DiscoverMemoryBacking()
        let diagnostics = DiscoverTestDiagnostics()
        let codec = fixedCodec(backing, diagnostics)
        let content = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 2))

        // backing 抛错 → write 返回 false、只记诊断、不抛给调用方
        backing.setWriteFailure(.diskFull)
        let failed = await codec.write(content, key: .section(.kuwoHot), day: day)
        XCTAssertFalse(failed)
        XCTAssertNil(backing.storedData("section-kuwoHot.json"))
        XCTAssertTrue(diagnostics.contains("write-failed section-kuwoHot.json"))
        XCTAssertTrue(diagnostics.contains("diskFull"))

        // 恢复后可写
        backing.setWriteFailure(nil)
        let ok = await codec.write(content, key: .section(.kuwoHot), day: day)
        XCTAssertTrue(ok)
        XCTAssertNotNil(backing.storedData("section-kuwoHot.json"))

        // 编码结果超过详情上限 → 不写、记 too-large（不抛）
        let huge = ArtistSummary(id: "1",
                                 name: String(repeating: "x", count: DiscoverCacheLocation.maxDetailFileBytes + 100),
                                 alias: nil, avatarURL: nil, fans: 0, songCount: 0, albumCount: 0)
        let tooBig = await codec.write(ArtistPage(total: 1, items: [huge]),
                                       key: .artistDirectory(category: 0, prefix: "", page: 1),
                                       day: day)
        XCTAssertFalse(tooBig)
        XCTAssertNil(backing.storedData("artists-all-hot-p1.json"))
        XCTAssertTrue(diagnostics.contains("too-large artists-all-hot-p1.json"))

        // remove 删文件
        await codec.remove(key: .section(.kuwoHot))
        XCTAssertNil(backing.storedData("section-kuwoHot.json"))
        XCTAssertNil(codec.read(DiscoverSectionContent.self, key: .section(.kuwoHot)))
    }

    func testRoundTripForEveryDetailKey() async throws {
        let backing = DiscoverMemoryBacking()
        let diagnostics = DiscoverTestDiagnostics()
        let codec = fixedCodec(backing, diagnostics)

        let square = discoverTestSquarePage(count: 2, total: 75, offset: 30)
        let squareWritten = await codec.write(square, key: .squarePage(.new, page: 1), day: day)
        XCTAssertTrue(squareWritten)

        let artists = discoverTestArtistsPage(count: 2)
        let artistsWritten = await codec.write(artists,
                                               key: .artistDirectory(category: 11, prefix: "A", page: 1),
                                               day: day)
        XCTAssertTrue(artistsWritten)

        let songs = discoverTestArtistSongs(artistID: "42", count: 2)
        let songsWritten = await codec.write(songs, key: .artistSongs(artistID: "42", page: 1),
                                             day: day)
        XCTAssertTrue(songsWritten)

        let releases = discoverTestLatestReleases(count: 2)
        let sectionWritten = await codec.write(DiscoverSectionContent.newReleases(releases),
                                               key: .section(.newReleases), day: day)
        XCTAssertTrue(sectionWritten)

        XCTAssertEqual(backing.fileNames, [
            "square-new-p1.json", "artists-11-A-p1.json", "artist-42-p1.json",
            "section-newReleases.json",
        ])
        XCTAssertEqual(codec.read(PlaylistSquarePage.self, key: .squarePage(.new, page: 1))?.payload,
                       square)
        XCTAssertEqual(codec.read(ArtistPage.self,
                                  key: .artistDirectory(category: 11, prefix: "A", page: 1))?.payload,
                       artists)
        XCTAssertEqual(codec.read(ArtistSongPage.self, key: .artistSongs(artistID: "42", page: 1))?.payload,
                       songs)
        let section = try XCTUnwrap(codec.read(DiscoverSectionContent.self,
                                               key: .section(.newReleases)))
        XCTAssertEqual(section.day, day)
        XCTAssertEqual(section.payload, .newReleases(releases))
        // 别的键读不到（键严格对应）
        XCTAssertNil(codec.read(ArtistPage.self,
                                key: .artistDirectory(category: 12, prefix: "A", page: 1)))
    }

    func testPrimeSectionsReturnsDecodableSectionsIncludingOldDay() async throws {
        let backing = DiscoverMemoryBacking()
        let diagnostics = DiscoverTestDiagnostics()
        let codec = fixedCodec(backing, diagnostics)

        let artistsContent = DiscoverSectionContent.artists(discoverTestArtistsPage(count: 2))
        let kuwoContent = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 3))
        let squareContent = DiscoverSectionContent.playlistSquare(discoverTestSquarePage(count: 2))
        _ = await codec.write(artistsContent, key: .section(.artists), day: oldDay)
        _ = await codec.write(kuwoContent, key: .section(.kuwoHot), day: day)
        _ = await codec.write(squareContent, key: .section(.playlistSquare), day: oldDay)
        _ = await codec.write(discoverTestPlaylistDetail(id: "9988"), key: .playlistDetail("9988"),
                              day: day)

        // 损坏、schema 更新、内容 section 与文件名不符 → 全部跳过并记诊断
        backing.seed(Data("garbage".utf8), fileName: "section-newReleases.json")
        let recent = try XCTUnwrap(discoverTestContent(.recentPlays))
        let recentData = try XCTUnwrap(DiscoverCacheCodec.encode(recent, day: day, savedAt: savedAt))
        backing.seed(discoverTestReplacingSchema(recentData, with: 9),
                     fileName: "section-recentPlays.json")
        let artistsData = try XCTUnwrap(DiscoverCacheCodec.encode(artistsContent, day: day,
                                                                  savedAt: savedAt))
        backing.seed(artistsData, fileName: "section-banner.json")
        backing.seed(Data("{}".utf8), fileName: "random.txt")

        let primed = codec.primeSections()

        XCTAssertEqual(Set(primed.keys), [.artists, .kuwoHot, .playlistSquare],
                       "只返回可解码且 section 身份一致的条目；含旧日")
        XCTAssertEqual(primed[.artists], DiscoverPrimedSection(day: oldDay, content: artistsContent))
        XCTAssertEqual(primed[.kuwoHot], DiscoverPrimedSection(day: day, content: kuwoContent))
        XCTAssertEqual(primed[.playlistSquare],
                       DiscoverPrimedSection(day: oldDay, content: squareContent))
        XCTAssertNil(primed[.newReleases], "损坏文件按 miss")
        XCTAssertNil(primed[.recentPlays], "schema 更新按 miss")
        XCTAssertNil(primed[.banner], "payload.sectionID 与文件名不一致按 miss")
        XCTAssertTrue(diagnostics.contains("decode-failed section-newReleases.json"))
        XCTAssertTrue(diagnostics.contains("decode-failed section-recentPlays.json"))
        XCTAssertTrue(diagnostics.contains("section-mismatch section-banner.json"))

        // 空 backing → 空 prime
        let empty = DiscoverCacheCodec(backing: DiscoverMemoryBacking(),
                                       diagnostics: DiscoverTestDiagnostics()).primeSections()
        XCTAssertTrue(empty.isEmpty)
    }
}
