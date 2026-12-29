import XCTest
@testable import JZCore

final class DownloadReducerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func enqueuedMachine() -> DownloadMachine {
        var machine = DownloadMachine()
        _ = machine.reduce(.enqueued(DownloadRequest(track: track(), quality: .standard)), now: now)
        return machine
    }

    private func track(_ title: String = "晴天") -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: "qq", raw: "1"), title: title,
                       artists: ["周杰伦"], album: "叶惠美", duration: 60,
                       coverURL: nil, platform: .qq)
    }

    private func audio(kbps: Int64 = 40) -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://cdn.example.com/a.mp3")!,
                      backend: "qq-official",
                      facts: AudioFacts(container: .mp3, totalBytes: 300_000,
                                        measuredKbps: kbps, measuredDuration: 60,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    func testHappyPathTransitionsAndEffects() {
        var machine = enqueuedMachine()
        XCTAssertEqual(machine.item?.status, .queued)
        XCTAssertEqual(machine.reduce(.startRequested, now: now), [.resolve, .persist])
        XCTAssertEqual(machine.item?.status, .resolving)

        let effects = machine.reduce(.resolveSucceeded(audio()), now: now)
        XCTAssertEqual(effects, [.startTransfer, .persist])
        XCTAssertEqual(machine.item?.status, .downloading)
        XCTAssertEqual(machine.item?.actualQuality, .standard)

        XCTAssertEqual(machine.reduce(.progress(DownloadProgress(receivedBytes: 150_000,
                                                                expectedBytes: 300_000)),
                                      now: now), [.persist])
        XCTAssertEqual(machine.reduce(.transferCompleted(bytes: 300_000), now: now),
                       [.verify, .persist])
        XCTAssertEqual(machine.item?.status, .verifying)
        XCTAssertEqual(machine.reduce(.verifyPassed, now: now), [.persist, .notifyCompleted])
        XCTAssertEqual(machine.item?.status, .completed)
        XCTAssertEqual(machine.item?.progress.fraction, 1)
    }

    func testLowerQualityStopsAndAsksBeforeTransfer() {
        var machine = DownloadMachine()
        _ = machine.reduce(.enqueued(DownloadRequest(track: track(), quality: .lossless)), now: now)
        _ = machine.reduce(.startRequested, now: now)
        let effects = machine.reduce(.resolveSucceeded(audio(kbps: 96)), now: now)
        XCTAssertEqual(effects, [.persist], "低档只能先问，不许直接开传")
        XCTAssertEqual(machine.item?.status, .awaitingConfirmation)

        XCTAssertEqual(machine.reduce(.confirmationAccepted, now: now), [.startTransfer, .persist])
        XCTAssertEqual(machine.item?.status, .downloading)
        XCTAssertEqual(machine.item?.confirmedLowerQuality, true)
    }

    func testDeclineCancels() {
        var machine = DownloadMachine()
        _ = machine.reduce(.enqueued(DownloadRequest(track: track(), quality: .lossless)), now: now)
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveSucceeded(audio(kbps: 96)), now: now)
        _ = machine.reduce(.confirmationDeclined, now: now)
        XCTAssertEqual(machine.item?.status, .cancelled)
        XCTAssertEqual(machine.item?.finishedAt, now)
    }

    func testProgressOnlyCountsWhileDownloading() {
        var machine = enqueuedMachine()
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveSucceeded(audio()), now: now)
        _ = machine.reduce(.transferCompleted(bytes: 300_000), now: now)
        let before = machine.item?.progress
        XCTAssertEqual(machine.reduce(.progress(DownloadProgress(receivedBytes: 1,
                                                                expectedBytes: 300_000)),
                                      now: now), [])
        XCTAssertEqual(machine.item?.progress, before, "已完成行不许再动进度")
    }

    func testVerificationFailureDeletesResidual() {
        var machine = enqueuedMachine()
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveSucceeded(audio()), now: now)
        _ = machine.reduce(.transferCompleted(bytes: 300_000), now: now)
        XCTAssertEqual(machine.reduce(.verifyFailed(.verifyFailed), now: now),
                       [.removeFile, .persist])
        XCTAssertEqual(machine.item?.status, .failed)
        XCTAssertEqual(machine.item?.failure, .verifyFailed)
    }

    func testTransferFailureIsTerminalWithoutRetry() {
        var machine = enqueuedMachine()
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveSucceeded(audio()), now: now)
        XCTAssertEqual(machine.reduce(.transferFailed(.offline), now: now),
                       [.removeFile, .persist])
        XCTAssertEqual(machine.item?.status, .failed)
        XCTAssertEqual(machine.item?.failure, .offline)
        XCTAssertEqual(machine.reduce(.progress(DownloadProgress(receivedBytes: 1,
                                                                expectedBytes: 10)),
                                      now: now), [], "失败后不再接受进度")
    }

    func testCancelIsTerminalAndRemovesFile() {
        var machine = enqueuedMachine()
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveSucceeded(audio()), now: now)
        XCTAssertEqual(machine.reduce(.cancelRequested, now: now), [.removeFile, .persist])
        XCTAssertEqual(machine.item?.status, .cancelled)
        XCTAssertEqual(machine.reduce(.cancelRequested, now: now).first,
                       .logIgnored("cancel"), "重复取消只记一条诊断")
    }

    func testRelaunchMarksInFlightInterrupted() {
        var machine = enqueuedMachine()
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveSucceeded(audio()), now: now)
        XCTAssertEqual(machine.reduce(.appRelaunched, now: now), [.persist])
        XCTAssertEqual(machine.item?.status, .failed)
        XCTAssertEqual(machine.item?.failure, .interrupted)
    }

    func testQueuedSurvivesRelaunch() {
        var machine = enqueuedMachine()
        XCTAssertEqual(machine.reduce(.appRelaunched, now: now), [], "排队中的任务不该被标失败")
        XCTAssertEqual(machine.item?.status, .queued)
    }

    func testRetryResetsFailureAndAllowsCompletedMissingFile() {
        var machine = enqueuedMachine()
        _ = machine.reduce(.startRequested, now: now)
        _ = machine.reduce(.resolveFailed(.noSource), now: now)
        XCTAssertEqual(machine.item?.status, .failed)
        XCTAssertEqual(machine.reduce(.retryRequested, now: now), [.persist])
        XCTAssertEqual(machine.item?.status, .queued)
        XCTAssertNil(machine.item?.failure)

        var missing = DownloadMachine(item: DownloadItem(track: track(),
                                                         requestedQuality: .standard,
                                                         status: .completed,
                                                         fileMissing: true))
        XCTAssertEqual(missing.reduce(.retryRequested, now: now), [.persist])
        XCTAssertEqual(missing.item?.status, .queued, "文件丢失的已完成项可以重下")
    }

    func testFilePresenceOnlyForCompleted() {
        var missing = DownloadMachine(item: DownloadItem(track: track(),
                                                         requestedQuality: .standard,
                                                         status: .completed))
        XCTAssertEqual(missing.reduce(.filePresence(missing: true), now: now), [.persist])
        XCTAssertEqual(missing.item?.fileMissing, true)
        XCTAssertEqual(missing.reduce(.filePresence(missing: true), now: now), [])

        var active = enqueuedMachine()
        XCTAssertEqual(active.reduce(.filePresence(missing: true), now: now), [],
                       "在途条目没有文件可丢")
    }

    func testUnknownEventIsIgnoredWithReason() {
        var machine = DownloadMachine()
        XCTAssertEqual(machine.reduce(.verifyPassed, now: now), [.logIgnored("verify-passed")])
        XCTAssertNil(machine.item)
    }

    func testFailureCodeRoundTripsEveryCase() {
        let cases: [AppFailure] = [
            .offline, .timeout, .cancelled, .noSource, .identityRejected, .decodeFailed,
            .placeholderRejected, .encryptedRejected, .fakeHTTP200, .diskFull, .fileMissing,
            .verifyFailed, .interrupted, .cellularBlocked,
            .permissionDenied(.files), .platformUnavailable(.kuwo), .httpStatus(503),
            .unknown("download-start"),
        ]
        for failure in cases {
            let code = AppFailureCode.encode(failure)
            XCTAssertEqual(AppFailureCode.decode(code), failure, "失败值必须可落盘：\(code)")
        }
        XCTAssertNil(AppFailureCode.decode("nonsense"))
    }

    func testPersistedStatusKeepsLegacyPending() {
        XCTAssertEqual(DownloadStatus(persisted: "pending"), .queued)
        XCTAssertEqual(DownloadStatus.queued.persistedValue, "pending")
        XCTAssertEqual(DownloadStatus(persisted: "downloading"), .downloading)
        XCTAssertEqual(DownloadStatus(persisted: "what"), .failed)
    }
}

final class DownloadQueriesTests: XCTestCase {
    private func item(_ title: String, artist: String = "周杰伦",
                      status: DownloadStatus = .completed,
                      bytes: Int64 = 1_000_000,
                      fileMissing: Bool = false,
                      createdAt: TimeInterval = 0) -> DownloadItem {
        DownloadItem(track: DisplayedTrack(id: TrackID(platform: "qq", raw: title),
                                           title: title, artists: [artist],
                                           album: "叶惠美", duration: 60,
                                           coverURL: nil, platform: .qq),
                     requestedQuality: .standard,
                     status: status,
                     progress: DownloadProgress(receivedBytes: bytes, expectedBytes: bytes),
                     createdAt: Date(timeIntervalSince1970: createdAt),
                     fileMissing: fileMissing)
    }

    func testSearchAndArtistAreAnded() {
        let items = [item("晴天"), item("稻香"), item("晴天", artist: "五月天")]
        XCTAssertEqual(DownloadListQuery.visible(items, keyword: "晴天", artist: nil).count, 2)
        XCTAssertEqual(DownloadListQuery.visible(items, keyword: "晴天", artist: "五月天").count, 1)
        XCTAssertEqual(DownloadListQuery.visible(items, keyword: "", artist: "五月天").count, 1)
        XCTAssertEqual(DownloadListQuery.visible(items, keyword: "稻香", artist: "五月天").count, 0)
    }

    func testSearchCoversAlbumAndArtist() {
        let items = [item("晴天")]
        XCTAssertEqual(DownloadListQuery.visible(items, keyword: "叶惠美", artist: nil).count, 1)
        XCTAssertEqual(DownloadListQuery.visible(items, keyword: "周杰", artist: nil).count, 1)
    }

    func testGroupsOrderAndSkipEmpty() {
        let items = [item("失败1", status: .failed), item("完成1"),
                     item("下载中", status: .downloading), item("取消", status: .cancelled)]
        let groups = DownloadListQuery.groups(items)
        XCTAssertEqual(groups.map(\.group), [.active, .completed, .failed])
        XCTAssertEqual(groups[0].items.first?.track.title, "下载中")
        XCTAssertFalse(groups.contains { $0.group == .failed && $0.items.isEmpty })
    }

    func testArtistsDedupedAndSorted() {
        let items = [item("a", artist: "周杰伦"), item("b", artist: "五月天"),
                     item("c", artist: "周杰伦")]
        XCTAssertEqual(DownloadListQuery.artists(items).count, 2)
    }

    func testArtistCountsMatchMatchesArtist() {
        let items = [item("a", artist: "周杰伦"), item("b", artist: "五月天"),
                     item("c", artist: "周杰伦"), item("d", artist: "周杰伦")]
        let counts = DownloadListQuery.artistCounts(items)
        XCTAssertEqual(counts["周杰伦"], 3)
        XCTAssertEqual(counts["五月天"], 1)
        for name in DownloadListQuery.artists(items) {
            XCTAssertEqual(counts[name] ?? 0,
                           items.filter { DownloadListQuery.matchesArtist($0.track, artist: name) }.count,
                           "胶囊曲数必须与歌手筛选同口径：\(name)")
        }
    }

    func testFilterArtistsUsesFuzzyNameEngine() {
        let names = ["周杰伦", "周杰伦乐队", "林俊杰", "五月天", "张杰"]
        XCTAssertEqual(DownloadListQuery.filterArtists(names, query: ""), names)
        XCTAssertEqual(DownloadListQuery.filterArtists(names, query: "周杰伦"),
                       ["周杰伦", "周杰伦乐队"])
        XCTAssertEqual(DownloadListQuery.filterArtists(names, query: "周伦"),
                       ["周杰伦", "周杰伦乐队"], "非连续子序列也能命中")
        XCTAssertEqual(DownloadListQuery.filterArtists(names, query: " 杰 "),
                       ["周杰伦", "周杰伦乐队", "林俊杰", "张杰"])
        XCTAssertTrue(DownloadListQuery.filterArtists(names, query: "沒有這個人").isEmpty)
        // 短拉丁片段不接受子序列噪音（旧弹层搜 jay 会冒出徐佳莹/蔡健雅/江越等 8 个无关歌手）。
        XCTAssertTrue(DownloadListQuery.filterArtists(["徐佳莹", "蔡健雅", "江越", "米津玄师"],
                                                      query: "jay").isEmpty)
    }

    func testArtistFilterIndexMatchesLegacyFilterAndSortsByCount() {
        let items = [item("a", artist: "周杰伦"), item("b", artist: "五月天"),
                     item("c", artist: "周杰伦"), item("d", artist: "周杰伦乐队"),
                     item("e", artist: "周杰伦乐队")]
        let index = DownloadListQuery.artistFilterIndex(items)
        XCTAssertEqual(index.map(\.name), ["周杰伦", "周杰伦乐队", "五月天"])
        XCTAssertEqual(index.first(where: { $0.name == "周杰伦" })?.count, 2)
        for query in ["", "周杰伦", "周伦", "jay", " 杰 ", "沒有這個人"] {
            let names = DownloadListQuery.artists(items)
            XCTAssertEqual(DownloadListQuery.filterArtistIndex(index, query: query).map(\.name),
                           Set(DownloadListQuery.filterArtists(names, query: query))
                               .sorted { lhs, rhs in
                                   let lc = index.first(where: { $0.name == lhs })?.count ?? 0
                                   let rc = index.first(where: { $0.name == rhs })?.count ?? 0
                                   if lc != rc { return lc > rc }
                                   return lhs.localizedCompare(rhs) == .orderedAscending
                               },
                           "预构建索引过滤必须与名字列过滤器同口径：\(query)")
        }
    }

    func testCompletedSummary() {
        let items = [item("a", bytes: 1_000_000), item("b", bytes: 2_000_000),
                     item("c", status: .failed, bytes: 500)]
        XCTAssertEqual(DownloadListQuery.completedCount(items), 2)
        XCTAssertEqual(DownloadListQuery.completedBytes(items), 3_000_000)
        // 同一「已完成」筛选：失败条目的时长不计入（每首 60s）。
        XCTAssertEqual(DownloadListQuery.completedSeconds(items), 120)
    }

    func testDurationTextMatchesOldHeader() {
        XCTAssertEqual(DownloadListQuery.durationText(0), "")
        XCTAssertEqual(DownloadListQuery.durationText(30), "1 分钟")
        XCTAssertEqual(DownloadListQuery.durationText(120), "2 分钟")
        XCTAssertEqual(DownloadListQuery.durationText(3600), "1 小时")
        XCTAssertEqual(DownloadListQuery.durationText(3660), "1 小时 1 分")
    }

    func testUnresolvedIncludesFailedAndMissingFiles() {
        let items = [item("失败", status: .failed), item("丢了", fileMissing: true),
                     item("好的")]
        let unresolved = DownloadListQuery.unresolved(items)
        XCTAssertEqual(unresolved.count, 2)
        let text = DownloadListQuery.unresolvedText(items)
        XCTAssertTrue(text.contains("周杰伦 - 失败"))
        XCTAssertTrue(text.contains("文件丢失"))
        XCTAssertEqual(text.split(separator: "\n").count, 2)
    }

    func testByteTextUsesPolicyScale() {
        XCTAssertEqual(ByteText.text(1_048_576), "1.0 MB")
        XCTAssertEqual(ByteText.text(15_728_640), "15 MB")
        XCTAssertEqual(ByteText.text(0), "0 B")
        XCTAssertEqual(ByteText.text(1_500 * DownloadPolicies.bytesPerMegabyte), "1.5 GB")
        XCTAssertEqual(ByteText.text(25_823 * DownloadPolicies.bytesPerMegabyte), "25 GB")
        XCTAssertEqual(ByteText.text(DownloadPolicies.bytesPerKilobyte), "1.0 KB")
        XCTAssertEqual(ByteText.text(DownloadPolicies.bytesPerTerabyte), "1.0 TB")
    }

    // MARK: - 2026-12-29 展示口径：未真正开始下载不展示（queued/resolving/awaitingConfirmation）

    func testOnlyStartedOrFinishedDownloadsAreListed() {
        let items = [item("排队", status: .queued), item("解析中", status: .resolving),
                     item("等确认", status: .awaitingConfirmation),
                     item("下载中", status: .downloading), item("校验中", status: .verifying),
                     item("完成", status: .completed), item("失败2", status: .failed),
                     item("取消", status: .cancelled)]
        let groups = DownloadListQuery.groups(items)
        let active = Set(groups.first { $0.group == .active }?.items.map(\.track.title) ?? [])
        let completed = Set(groups.first { $0.group == .completed }?.items.map(\.track.title) ?? [])
        let failed = Set(groups.first { $0.group == .failed }?.items.map(\.track.title) ?? [])

        XCTAssertEqual(active, ["下载中", "校验中"], "只有真正开始下载才进「进行中」")
        XCTAssertEqual(completed, ["完成"])
        XCTAssertEqual(failed, ["失败2"], "失败仍保留（可左滑重试）")
        let listed = Set(DownloadListQuery.listed(items).map(\.track.title))
        XCTAssertFalse(listed.contains("排队"))
        XCTAssertFalse(listed.contains("解析中"))
        XCTAssertFalse(listed.contains("等确认"), "等用户确认「只有标准」时还没开始下载，不得展示")
        XCTAssertFalse(listed.contains("取消"))
        XCTAssertEqual(DownloadListQuery.activeCount(items), 2, "角标与「进行中」分组同口径")
        XCTAssertTrue(DownloadListQuery.hasListed(items))
    }

    func testOnlyUnstartedDownloadsHaveNoListedItems() {
        let items = [item("排队", status: .queued), item("解析中", status: .resolving),
                     item("等确认", status: .awaitingConfirmation),
                     item("取消", status: .cancelled)]
        XCTAssertFalse(DownloadListQuery.hasListed(items),
                       "只有未开始下载的记录时应走空态，而不是「没有匹配的歌」")
        XCTAssertTrue(DownloadListQuery.groups(items).isEmpty)
        XCTAssertEqual(DownloadListQuery.activeCount(items), 0, "未开始下载不计底栏角标")
    }

    /// 状态机语义不变：`isActive` 仍覆盖排队/解析/待确认（取消/重试/重启对账都要处理），
    /// 与下载页展示口径分开（展示唯一看 `DownloadGroup.group(for:)`）。
    func testIsActiveStillCoversPreStartStatesForStateMachine() {
        XCTAssertTrue(DownloadStatus.queued.isActive)
        XCTAssertTrue(DownloadStatus.resolving.isActive)
        XCTAssertTrue(DownloadStatus.awaitingConfirmation.isActive)
        XCTAssertNil(DownloadGroup.group(for: .awaitingConfirmation))
    }
}
