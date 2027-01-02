import XCTest
import JZCore
@testable import JZDomain

/// T130：下载已存在歌曲的重复确认 —— 唯一 IdentityEngine 口径的词条匹配/投影、
/// 引擎的查重（只读）/并存（强建新份）/覆盖（删同录音旧条目再下）/取消（无副作用）/确认后仅 Wi-Fi 拦截。
@MainActor
final class DownloadDuplicateTests: XCTestCase {
    // MARK: - 夹具

    private func track(_ title: String, artists: [String], album: String = "叶惠美",
                       duration: TimeInterval = 60, platform: String = "qq",
                       raw: String) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform, raw: raw), title: title,
                       artists: artists, album: album, duration: duration,
                       coverURL: "https://img.example/cover.jpg",
                       platform: MusicPlatform(rawValue: platform) ?? .qq)
    }

    private func completedItem(_ track: DisplayedTrack, bytes: Int64 = 2_000_000,
                               createdAt: TimeInterval = 1_800_000_000,
                               finishedAt: TimeInterval? = nil,
                               fileMissing: Bool = false,
                               fileName: String? = nil, fileNameSet: Bool = true) -> DownloadItem {
        let name = fileName ?? "\(track.artistLine) - \(track.title).mp3"
        return DownloadItem(track: track, requestedQuality: .high, actualQuality: .high,
                            backend: BackendID("qq-official"), container: .mp3,
                            status: .completed,
                            progress: DownloadProgress(receivedBytes: bytes, expectedBytes: bytes),
                            fileName: fileNameSet ? name : nil,
                            localPath: "Download/Music/\(name)",
                            createdAt: Date(timeIntervalSince1970: createdAt),
                            finishedAt: finishedAt.map(Date.init(timeIntervalSince1970:)),
                            fileMissing: fileMissing)
    }

    @MainActor
    private final class Harness {
        let engine: DownloadEngine
        let transport: FakeDownloadTransport
        let files: FakeDownloadFiles
        let notifier: FakeDownloadNotifier
        let network: FakeDownloadNetwork
        let store: MemoryDownloadFileStore

        init(network: FakeDownloadNetwork = FakeDownloadNetwork(),
             settings: FakeDownloadSettings = FakeDownloadSettings(),
             files: FakeDownloadFiles = FakeDownloadFiles()) {
            let records = DownloadRecordStore(files: MemoryDownloadFileStore(),
                                              diagnostics: FakeLyricsDiagnostics())
            self.transport = FakeDownloadTransport()
            self.files = files
            self.notifier = FakeDownloadNotifier()
            self.network = network
            self.store = MemoryDownloadFileStore()
            self.engine = DownloadEngine(streams: FakeQualityStream(audio: resolvedAudio()),
                                         transport: transport, files: files,
                                         records: records, network: network,
                                         settings: settings, notifier: notifier,
                                         diagnostics: FakeLyricsDiagnostics())
        }

        /// 等目标路径真的写进记录再传字节：`.downloading` 与 `localPath` 之间有一个 await 窗口。
        func finish(_ id: DownloadID, bytes: Int = 300_000) async {
            var path: String?
            for _ in 0..<1000 {
                if let item = await engine.items().first(where: { $0.id == id }),
                   item.status == .downloading, let local = item.localPath {
                    path = local
                    break
                }
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            guard let path else {
                return XCTFail("应有落盘路径")
            }
            await files.put(mp3Body(bytes: bytes), at: path)
            await transport.emit(.completed(id, path: path, bytes: Int64(bytes)))
            for _ in 0..<1000 {
                if await engine.items().first(where: { $0.id == id })?.status == .completed { break }
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
        }

        func complete(_ track: DisplayedTrack, quality: QualityTier = .standard,
                      bytes: Int = 300_000) async -> DownloadID {
            guard case .queued(let id) = await engine.enqueue(track, quality: quality) else {
                XCTFail("应入队")
                return DownloadID()
            }
            await finish(id, bytes: bytes)
            return id
        }
    }

    // MARK: - 纯规则：匹配 / 主条目 / 投影 / 动作路由 / 文件名

    func testPromptRequiresConfirmationForSameTrackIDCompletedEntry() async {
        let existingTrack = track("晴天", artists: ["周杰伦"], raw: "song-1")
        // 同一 TrackID 即使展示元数据被改过（歌手不同）也算库里已有。
        let requested = track("晴天", artists: ["张三"], raw: "song-1")
        let existing = completedItem(existingTrack)
        let prompt = DownloadDuplicateRules.prompt(items: [existing], track: requested,
                                                   quality: .lossless)
        XCTAssertEqual(prompt?.existing.id, existing.id, "同一 TrackID 已完成条目必须要求确认")
        XCTAssertEqual(prompt?.matchCount, 1)
        XCTAssertEqual(prompt?.requested, requested)
        XCTAssertEqual(prompt?.quality, .lossless)
    }

    func testPromptMatchesSameRecordingWithBracketedTitle() async {
        let existing = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-1"))
        let requested = track("晴天（电视剧《不能说的秘密》插曲）", artists: ["周杰伦"],
                              platform: "netease", raw: "song-2")
        let prompt = DownloadDuplicateRules.prompt(items: [existing], track: requested,
                                                   quality: .standard)
        XCTAssertEqual(prompt?.existing.id, existing.id, "带括号歌名写法差异应视为同一首")
    }

    func testPromptMatchesSameRecordingWithArtistAliasesAndRomanizedName() async {
        let bracketAlias = completedItem(track("LilaS", artists: ["瑞葵(mizuki)"],
                                               album: "Demo", raw: "qq-a"))
        let requestedBracket = track("LilaS", artists: ["mizuki"], album: "Demo",
                                     platform: "netease", raw: "ne-b")
        XCTAssertNotNil(DownloadDuplicateRules.prompt(items: [bracketAlias],
                                                      track: requestedBracket, quality: .high),
                        "歌手括号别名写法应视为同一首")

        let romaji = completedItem(track("LilaS", artists: ["たかはしほのか"],
                                         album: "Demo", raw: "qq-c"))
        let requestedRomaji = track("LilaS", artists: ["Honoka Takahashi"], album: "Demo",
                                    platform: "netease", raw: "ne-d")
        XCTAssertNotNil(DownloadDuplicateRules.prompt(items: [romaji],
                                                      track: requestedRomaji, quality: .high),
                        "歌手名转写写法应视为同一首（T124 口径）")
    }

    func testPromptIgnoresDifferentVersions() async {
        let studio = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-1"))
        let live = track("晴天 (Live)", artists: ["周杰伦"], platform: "netease", raw: "song-live")
        let instrumental = track("晴天 (伴奏)", artists: ["周杰伦"], platform: "netease",
                                 raw: "song-inst")
        XCTAssertNil(DownloadDuplicateRules.prompt(items: [studio], track: live, quality: .high),
                     "live 与 studio 不是同一首")
        XCTAssertNil(DownloadDuplicateRules.prompt(items: [studio], track: instrumental,
                                                   quality: .high),
                     "instrumental 与 studio 不是同一首")
    }

    func testPromptIgnoresDifferentArtist() async {
        let existing = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-1"))
        let other = track("晴天", artists: ["张三"], platform: "netease", raw: "song-2")
        XCTAssertNil(DownloadDuplicateRules.prompt(items: [existing], track: other,
                                                   quality: .high),
                     "不同歌手不是同一首")
    }

    func testPromptIgnoresIncompleteOrMissingEntries() async {
        let song = track("晴天", artists: ["周杰伦"], raw: "song-1")
        var missing = completedItem(song, fileMissing: true)
        missing.fileMissing = true
        var failed = completedItem(song)
        failed.status = .failed
        var active = completedItem(song)
        active.status = .downloading
        var cancelled = completedItem(song)
        cancelled.status = .cancelled
        let items = [missing, failed, active, cancelled]
        XCTAssertNil(DownloadDuplicateRules.prompt(items: items, track: song, quality: .high),
                     "只有已完成且文件在的条目才算已有")
    }

    func testPromptPicksNewestCompletedEntryAndCountsAllMatches() async {
        let old = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-1"),
                                createdAt: 100, finishedAt: 200)
        let newer = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-2"),
                                  createdAt: 150, finishedAt: 300)
        let prompt = DownloadDuplicateRules.prompt(items: [old, newer], track: old.track,
                                                   quality: .standard)
        XCTAssertEqual(prompt?.existing.id, newer.id, "展示最近完成的一份")
        XCTAssertEqual(prompt?.matchCount, 2)
        XCTAssertEqual(Set(prompt?.matchIDs ?? []), Set([old.id, newer.id]))
    }

    func testPromptDetailsProjectAvailableFieldsOnly() async {
        let full = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-1"),
                                 bytes: 3_200_000,
                                 fileName: "周杰伦 - 晴天.mp3")
        let details = DownloadDuplicateRules.details(for: full)
        XCTAssertEqual(details.title, "晴天")
        XCTAssertEqual(details.artistLine, "周杰伦")
        XCTAssertEqual(details.album, "叶惠美")
        XCTAssertEqual(details.duration, "1:00")
        XCTAssertEqual(details.quality, "高品 · MP3")
        XCTAssertEqual(details.size, ByteText.text(3_200_000))
        XCTAssertEqual(details.coverURL, "https://img.example/cover.jpg")

        var sparse = completedItem(track("晴天", artists: [], album: "", duration: 0,
                                         raw: "song-sparse"),
                                   bytes: 0, fileNameSet: false)
        sparse.container = .unknown
        sparse.actualQuality = nil
        sparse.track = DisplayedTrack(id: sparse.track.id, title: "晴天", artists: [],
                                      album: "", duration: 0, coverURL: nil, platform: .qq)
        let bare = DownloadDuplicateRules.details(for: sparse)
        XCTAssertNil(bare.album, "空专辑不显示")
        XCTAssertNil(bare.duration, "未知时长不显示")
        XCTAssertNil(bare.size, "取不到大小不显示")
        XCTAssertNil(bare.coverURL, "没有封面地址不编造，交给占位")
        XCTAssertNil(bare.coverFallbackURL, "没有文件名就没有旁车兜底")
        XCTAssertEqual(bare.quality, "高品", "容器未知只显示档位，不编造格式")

        let sidecar = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-sidecar"),
                                    fileName: "周杰伦 - 晴天.mp3")
        var noCover = sidecar
        noCover.track = DisplayedTrack(id: sidecar.track.id, title: "晴天", artists: ["周杰伦"],
                                       album: "叶惠美", duration: 60, coverURL: nil, platform: .qq)
        let fallback = DownloadDuplicateRules.details(for: noCover)
        XCTAssertNil(fallback.coverURL)
        XCTAssertEqual(fallback.coverFallbackURL,
                       LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName:
                           "周杰伦 - 晴天.mp3"),
                       "封面地址缺失时复用旁车路径（TrackArtwork 已有兜底）")
    }

    func testDuplicatePlanRoutesCancelKeepBothAndReplace() async {
        let existing = completedItem(track("晴天", artists: ["周杰伦"], raw: "song-1"))
        let requested = track("晴天", artists: ["周杰伦"], raw: "song-2")
        guard let prompt = DownloadDuplicateRules.prompt(items: [existing], track: requested,
                                                         quality: .lossless) else {
            return XCTFail("应有已存在提示")
        }
        XCTAssertNil(prompt.plan(for: .cancel), "取消不做任何动作")
        let keep = prompt.plan(for: .keepBoth)
        XCTAssertEqual(keep?.track, requested)
        XCTAssertEqual(keep?.quality, .lossless)
        XCTAssertEqual(keep?.deleteIDs, [], "并存不删任何条目")
        let replace = prompt.plan(for: .replace)
        XCTAssertEqual(replace?.deleteIDs, [existing.id], "覆盖只删提示里判为同录音的条目")
        XCTAssertEqual(replace?.quality, .lossless)
    }

    func testUniqueFileNameAvoidsOverwritingExistingCopy() async {
        let base = "周杰伦 - 晴天.mp3"
        XCTAssertEqual(DownloadFileNaming.uniqueFileName(base, taken: []), base)
        XCTAssertEqual(DownloadFileNaming.uniqueFileName(base, taken: [base]),
                       "周杰伦 - 晴天 (2).mp3")
        XCTAssertEqual(DownloadFileNaming.uniqueFileName(base,
                                                         taken: [base, "周杰伦 - 晴天 (2).mp3"]),
                       "周杰伦 - 晴天 (3).mp3")
        XCTAssertEqual(DownloadFileNaming.uniqueFileName(base,
                                                         taken: [base.lowercased()]),
                       "周杰伦 - 晴天 (2).mp3",
                       "文件名比较大小写不敏感，避免在 iOS 文件系统上互相覆盖")
    }

    // MARK: - 引擎：查重只读 / 并存 / 覆盖 / 删除失败 / 仅 Wi-Fi

    func testEngineDuplicateLookupIsReadOnlyAndReturnsCompletedEntry() async {
        let harness = Harness()
        let id = await harness.complete(downloadSong())
        let startsBefore = await harness.transport.started.count
        let itemsBefore = await harness.engine.items()
        let entries = await harness.engine.duplicateEntries(for: downloadSong())
        XCTAssertEqual(entries.map(\.id), [id], "查重必须返回已完成且文件在的同录音条目")
        let prompt = DownloadDuplicateRules.prompt(items: entries, track: downloadSong(),
                                                   quality: .high)
        XCTAssertEqual(prompt?.existing.id, id)
        let startsAfter = await harness.transport.started.count
        let itemsAfter = await harness.engine.items()
        XCTAssertEqual(startsAfter, startsBefore, "查重/展示提示前不许触网")
        XCTAssertEqual(itemsAfter, itemsBefore, "查重/展示提示不改库")
        let exists = await harness.files.exists(at: itemsBefore[0].localPath ?? "")
        XCTAssertTrue(exists, "查重不能删文件")
    }

    func testCancelPlanLeavesLibraryFilesAndTransferUntouched() async {
        let harness = Harness()
        let id = await harness.complete(downloadSong())
        guard let before = await harness.engine.items().first(where: { $0.id == id }) else {
            return XCTFail("应有已完成条目")
        }
        let startsBefore = await harness.transport.started.count
        let entries = await harness.engine.duplicateEntries(for: downloadSong())
        guard let prompt = DownloadDuplicateRules.prompt(items: entries, track: downloadSong(),
                                                         quality: .lossless) else {
            return XCTFail("应提示已存在")
        }
        XCTAssertNil(prompt.plan(for: .cancel), "取消不路由到任何引擎动作")
        let itemsAfter = await harness.engine.items()
        XCTAssertEqual(itemsAfter, [before], "取消不新增记录、不改旧记录")
        let exists = await harness.files.exists(at: before.localPath ?? "")
        XCTAssertTrue(exists, "取消不删文件")
        let startsAfter = await harness.transport.started.count
        XCTAssertEqual(startsAfter, startsBefore, "取消不发起下载")
    }

    func testEngineKeepBothCreatesSecondRecordAndDistinctFileName() async {
        let harness = Harness()
        let first = await harness.complete(downloadSong())
        guard case .queued(let second) = await harness.engine.enqueueKeepingBoth(
            downloadSong(), quality: .standard) else {
            return XCTFail("并存必须强制新建一份，不能返回 alreadyDownloaded")
        }
        XCTAssertNotEqual(second, first, "记录 id 必须是新的")
        await harness.finish(second)
        let items = await harness.engine.items()
        XCTAssertEqual(items.count, 2, "两份记录都保留")
        guard let original = items.first(where: { $0.id == first }),
              let copy = items.first(where: { $0.id == second }) else {
            return XCTFail("应有两份记录")
        }
        XCTAssertEqual(original.fileName, "周杰伦 - 晴天.mp3")
        XCTAssertEqual(copy.fileName, "周杰伦 - 晴天 (2).mp3", "第二份另起文件名，不覆盖第一份")
        XCTAssertNotEqual(original.localPath, copy.localPath)
        XCTAssertEqual(original.status, .completed)
        XCTAssertEqual(copy.status, .completed)
        let originalExists = await harness.files.exists(at: original.localPath ?? "")
        let copyExists = await harness.files.exists(at: copy.localPath ?? "")
        XCTAssertTrue(originalExists, "第一份文件仍在")
        XCTAssertTrue(copyExists, "第二份文件也落盘")
    }

    func testEngineReplaceDeletesOnlySameRecordingCompletedEntriesAndDownloadsNew() async {
        let harness = Harness()
        let songA = track("晴天", artists: ["周杰伦"], raw: "song-1")
        let songB = track("稻香", artists: ["周杰伦"], raw: "song-2")
        let first = await harness.complete(songA)
        let other = await harness.complete(songB)
        guard let completedA = await harness.engine.items().first(where: { $0.id == first }),
              let fileNameA = completedA.fileName,
              let localPathA = completedA.localPath else {
            return XCTFail("应有旧条目路径")
        }
        let coverPath = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileNameA)
        let lyricsPath = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileNameA)
        await harness.files.put(Data("cover".utf8), at: coverPath)
        await harness.files.put(Data("lyric".utf8), at: lyricsPath)
        let startsBefore = await harness.transport.started.count

        let requested = track("晴天（电视剧插曲）", artists: ["周杰伦"],
                              platform: "netease", raw: "song-3")
        let matches = await harness.engine.duplicateEntries(for: requested)
        XCTAssertEqual(matches.map(\.id), [first], "只命中同一录音的已完成条目")
        guard let prompt = DownloadDuplicateRules.prompt(items: matches, track: requested,
                                                         quality: .standard) else {
            return XCTFail("应要求确认")
        }
        let result = await harness.engine.enqueueReplacingDuplicates(
            requested, quality: .standard, deleteIDs: prompt.matchIDs)
        guard case .queued(let replacement) = result else {
            return XCTFail("覆盖应先删旧再下新的，实际 \(result)")
        }
        XCTAssertNotEqual(replacement, first, "新下载是新的记录 id")
        await harness.finish(replacement)

        let items = await harness.engine.items()
        XCTAssertEqual(Set(items.map(\.id)), Set([other, replacement]),
                       "旧同录音条目删掉，其它歌与新下载保留")
        let oldAudio = await harness.files.exists(at: localPathA)
        let oldCover = await harness.files.exists(at: coverPath)
        let oldLyrics = await harness.files.exists(at: lyricsPath)
        XCTAssertFalse(oldAudio, "旧音频文件删掉")
        XCTAssertFalse(oldCover, "旧封面旁车删掉")
        XCTAssertFalse(oldLyrics, "旧歌词旁车删掉")
        guard let keptB = items.first(where: { $0.id == other }),
              let newItem = items.first(where: { $0.id == replacement }) else {
            return XCTFail("应保留其它歌与新下载")
        }
        let bExists = await harness.files.exists(at: keptB.localPath ?? "")
        let newExists = await harness.files.exists(at: newItem.localPath ?? "")
        XCTAssertTrue(bExists, "不同录音的已完成条目不许被删")
        XCTAssertTrue(newExists, "新下载文件落盘")
        XCTAssertEqual(newItem.status, .completed)
        let startsAfter = await harness.transport.started.count
        XCTAssertEqual(startsAfter, startsBefore + 1, "删旧后再发起一次新传输")
    }

    func testEngineReplaceDeletionFailureIsReportedAndOldEntryKept() async {
        let harness = Harness()
        let first = await harness.complete(downloadSong())
        guard let old = await harness.engine.items().first(where: { $0.id == first }),
              let oldPath = old.localPath else {
            return XCTFail("应有旧条目路径")
        }
        await harness.files.refuseRemoval(at: oldPath)
        let startsBefore = await harness.transport.started.count
        let result = await harness.engine.enqueueReplacingDuplicates(
            downloadSong(), quality: .standard, deleteIDs: [first])
        XCTAssertEqual(result, .rejected(.unknown(FailureCopy.downloadDuplicateDeleteFailedCode)),
                       "旧文件删不掉必须返回明确失败，不静默继续下载")
        let items = await harness.engine.items()
        XCTAssertEqual(items.map(\.id), [first], "删除失败时旧条目保留，不新建记录")
        let exists = await harness.files.exists(at: oldPath)
        XCTAssertTrue(exists, "删除失败时旧文件仍在")
        let startsAfter = await harness.transport.started.count
        XCTAssertEqual(startsAfter, startsBefore, "删除失败不得发起新传输")
        let copy = FailureCopy.message(for: .unknown(FailureCopy.downloadDuplicateDeleteFailedCode))
        XCTAssertEqual(copy, FailureCopy.downloadDuplicateDeleteFailed)
        XCTAssertTrue(copy.contains("再试"), "删除失败文案要有下一步")
        XCTAssertNotEqual(copy, FailureCopy.message(for: .unknown("whatever")),
                          "删除失败不能落到含糊的通用文案")
    }

    func testWifiOnlyBlocksAfterConfirmationAndKeepsOldEntry() async {
        let network = FakeDownloadNetwork(cellular: false)
        let harness = Harness(network: network,
                              settings: FakeDownloadSettings(wifiOnly: true))
        let id = await harness.complete(downloadSong())
        await network.setCellular(true)
        let startsBefore = await harness.transport.started.count

        let entries = await harness.engine.duplicateEntries(for: downloadSong())
        XCTAssertEqual(entries.map(\.id), [id], "确认前只查库，不触网")
        let prompt = DownloadDuplicateRules.prompt(items: entries, track: downloadSong(),
                                                   quality: .high)
        XCTAssertNotNil(prompt)
        let startsAfterLookup = await harness.transport.started.count
        XCTAssertEqual(startsAfterLookup, startsBefore, "展示提示前不得发起传输")

        let keep = await harness.engine.enqueueKeepingBoth(downloadSong(), quality: .high)
        XCTAssertEqual(keep, .rejected(.cellularBlocked), "确认并存后仅 Wi-Fi 仍要拦")
        let replace = await harness.engine.enqueueReplacingDuplicates(
            downloadSong(), quality: .high, deleteIDs: prompt?.matchIDs ?? [])
        XCTAssertEqual(replace, .rejected(.cellularBlocked), "确认覆盖后仅 Wi-Fi 仍要拦")
        let items = await harness.engine.items()
        XCTAssertEqual(items.map(\.id), [id], "被拦时不准先删旧，也不新建记录")
        let startsAfter = await harness.transport.started.count
        XCTAssertEqual(startsAfter, startsBefore, "被拦时不得发起传输")
        let exists = await harness.files.exists(at: items[0].localPath ?? "")
        XCTAssertTrue(exists, "被拦时旧文件原样保留")
    }
}
