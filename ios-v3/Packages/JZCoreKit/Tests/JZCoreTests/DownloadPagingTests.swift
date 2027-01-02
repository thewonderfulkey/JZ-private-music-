import XCTest
@testable import JZCore

/// T123（M8-26）：下载页首屏窗口（旧版 `DownloadListPaging` 口径）唯一策略的纯逻辑判据。
final class DownloadPagingTests: XCTestCase {
    private func item(_ title: String, status: DownloadStatus = .completed,
                      createdAt: TimeInterval = 0) -> DownloadItem {
        DownloadItem(track: DisplayedTrack(id: TrackID(platform: "qq", raw: title),
                                           title: title, artists: ["演示歌手"],
                                           album: "演示专辑", duration: 60,
                                           coverURL: nil, platform: .qq),
                     requestedQuality: .standard,
                     status: status,
                     progress: DownloadProgress(receivedBytes: 1, expectedBytes: 1),
                     createdAt: Date(timeIntervalSince1970: createdAt))
    }

    func testFirstFrameIsEightAndPagesAreMonotonicWithoutDuplicates() {
        XCTAssertEqual(DownloadListPaging.firstFrame, 8)
        XCTAssertEqual(DownloadListPaging.fillTarget, 80)
        XCTAssertEqual(DownloadListPaging.fillChunk, 4)
        XCTAssertEqual(DownloadListPaging.pageStep, 24)
        let items = (1...681).map { item(String(format: "%03d", $0), createdAt: TimeInterval(681 - $0)) }
        let sorted = DownloadListQuery.displayOrdered(items)
        XCTAssertEqual(DownloadListPaging.shownCount(sorted, limit: DownloadListPaging.firstFrame), 8)
        var limit = DownloadListPaging.firstFrame
        let firstPage = DownloadListPaging.page(sorted, limit: limit)
        XCTAssertEqual(Set(firstPage.map(\.id)).count, 8, "首屏 8 行且不重复")
        var previousIDs = Set(firstPage.map(\.id))
        var pages = 1
        while DownloadListPaging.hasMore(sorted, limit: limit) {
            let next = DownloadListPaging.nextLimit(limit, restCount: DownloadListPaging.restCount(sorted))
            XCTAssertGreaterThan(next, limit, "继续加载必须推进窗口")
            limit = next
            pages += 1
            let current = DownloadListPaging.page(sorted, limit: limit)
            let currentIDs = Set(current.map(\.id))
            XCTAssertEqual(currentIDs.count, current.count, "窗口内不能有重复行")
            XCTAssertTrue(previousIDs.isSubset(of: currentIDs), "继续加载不能丢已显示的行")
            XCTAssertGreaterThan(currentIDs.count, previousIDs.count, "继续加载必须露出新行")
            previousIDs = currentIDs
        }
        XCTAssertEqual(previousIDs.count, 681, "分页不能丢行")
        XCTAssertEqual(limit, 681)
        XCTAssertEqual(DownloadListPaging.nextLimit(681, restCount: 681), 681, "到底了不再涨")
        XCTAssertEqual(DownloadListPaging.nextLimit(640, restCount: 681), 664, "继续加载步长 24")
        XCTAssertEqual(pages, 1 + (681 - 8 + 23) / 24)
    }

    func testFillChunksStopAtTarget() {
        XCTAssertEqual(DownloadListPaging.nextFillLimit(8, target: 80), 12)
        XCTAssertEqual(DownloadListPaging.nextFillLimit(76, target: 80), 80)
        XCTAssertEqual(DownloadListPaging.nextFillLimit(80, target: 80), 80)
        XCTAssertEqual(DownloadListPaging.nextFillLimit(12, target: 5), 5)
        var limit = DownloadListPaging.firstFrame
        var steps = 0
        while limit < DownloadListPaging.fillTarget {
            limit = DownloadListPaging.nextFillLimit(limit, target: DownloadListPaging.fillTarget)
            steps += 1
        }
        XCTAssertEqual(limit, 80)
        XCTAssertEqual(steps, 18, "8 → 80 每拍 +4 = 18 拍")
    }

    func testActiveRowsAlwaysShownAndGroupOrderKept() {
        let items = [item("完成1"), item("下载中", status: .downloading),
                     item("失败1", status: .failed), item("完成2")]
        let sorted = DownloadListQuery.displayOrdered(items)
        let page = DownloadListPaging.page(sorted, limit: 1)
        XCTAssertEqual(page.map(\.status), [.downloading, .completed], "进行中全留，其余只取窗口")
        XCTAssertEqual(DownloadListQuery.groups(page).map(\.group), [.active, .completed])
        let full = DownloadListPaging.page(sorted, limit: 100)
        XCTAssertEqual(DownloadListQuery.groups(full).map(\.group), [.active, .completed, .failed],
                       "窗口足够大时组序仍 active → completed → failed")
        // 进行中不占窗口预算：limit 0 也仍显示进行中行
        XCTAssertEqual(DownloadListPaging.page(sorted, limit: 0).map(\.track.title), ["下载中"])
    }

    func testSearchUsesFilteredTotalAndEmptyHasNoMore() {
        let items = (1...30).map { item("演示歌曲 \($0)") } + [item("其他", createdAt: 100)]
        let filtered = DownloadListQuery.visible(items, keyword: "演示歌曲", artist: nil)
        let sorted = DownloadListQuery.displayOrdered(filtered)
        XCTAssertEqual(sorted.count, 30, "总数用完整筛选结果")
        XCTAssertEqual(DownloadListPaging.page(sorted, limit: 8).count, 8)
        XCTAssertTrue(DownloadListPaging.hasMore(sorted, limit: 8))
        XCTAssertEqual(DownloadListPaging.nextLimit(8, restCount: DownloadListPaging.restCount(sorted)), 30,
                       "继续加载不越过筛选后总数")
        XCTAssertFalse(DownloadListPaging.hasMore(sorted, limit: 30))
        let none = DownloadListQuery.visible(items, keyword: "不存在", artist: nil)
        XCTAssertTrue(none.isEmpty)
        XCTAssertFalse(DownloadListPaging.hasMore([], limit: 8))
        // 换词后窗口回到首屏由视图 resetPaging 负责；策略侧保证从 firstFrame 重新开始无残留
        XCTAssertEqual(DownloadListPaging.page(sorted, limit: DownloadListPaging.firstFrame).count, 8)
    }

    func testLimitRevealingCoversTargetRow() {
        let items = [item("下载中", status: .downloading)] + (1...20).map { item("完成\($0)") }
        let sorted = DownloadListQuery.displayOrdered(items)
        XCTAssertEqual(DownloadListPaging.limitRevealing(index: 0, in: sorted), 0, "进行中行不需要扩窗")
        XCTAssertEqual(DownloadListPaging.limitRevealing(index: 10, in: sorted), 10)
        XCTAssertEqual(DownloadListPaging.page(sorted, limit: 10).count, 11)
        XCTAssertEqual(DownloadListPaging.limitRevealing(index: 99, in: sorted), 0, "越界安全")
        // 索引 10 那行在 limit 10 的窗口里确实存在
        let target = sorted[10]
        XCTAssertTrue(DownloadListPaging.page(sorted, limit: 10).contains { $0.id == target.id })
        XCTAssertFalse(DownloadListPaging.page(sorted, limit: 9).contains { $0.id == target.id })
    }

    /// T126：轻量 restCount（不排序）必须与按展示顺序算的 restCount 同口径；
    /// 定位扩窗索引必须用展示顺序 displayOrdered（有失败行时 sortedAll 的顺序不同，会错位）。
    func testRestCountWithoutSortingAndLocateUsesDisplayOrder() {
        let items = [item("下载中", status: .downloading), item("排队", status: .queued),
                     item("取消", status: .cancelled)]
            + (1...30).map { item("完成\($0)") }
            + (1...5).map { item("失败\($0)", status: .failed) }
        let ordered = DownloadListQuery.displayOrdered(items)
        XCTAssertEqual(DownloadListPaging.restCount(visible: items),
                       DownloadListPaging.restCount(ordered),
                       "补行上限的轻量计数必须与展示顺序口径一致（排队/取消不展示、不计数）")
        XCTAssertEqual(DownloadListPaging.restCount(visible: items), 35)

        let sortedAll = DownloadListQuery.sortedAll(items)
        let failedOrdered = ordered.firstIndex { $0.track.title == "失败1" }!
        let failedSorted = sortedAll.firstIndex { $0.track.title == "失败1" }!
        XCTAssertNotEqual(failedSorted, failedOrdered, "有失败行时两套顺序不同 → 定位必须用 displayOrdered")
        let need = DownloadListPaging.limitRevealing(index: failedOrdered, in: ordered)
        XCTAssertTrue(DownloadListPaging.page(ordered, limit: need).contains { $0.track.title == "失败1" },
                      "按展示顺序扩窗后窗口必须包含失败目标")
        let doneOrdered = ordered.firstIndex { $0.track.title == "完成5" }!
        let doneNeed = DownloadListPaging.limitRevealing(index: doneOrdered, in: ordered)
        XCTAssertEqual(doneNeed, 5, "已完成目标按展示顺序只扩到它所在的位置")
        XCTAssertTrue(DownloadListPaging.page(ordered, limit: doneNeed).contains { $0.track.title == "完成5" })
    }

    func testPagingDoesNotChangeFullFilteredScope() {
        let items = (1...50).map { item("演示歌曲 \($0)") }
        let full = DownloadListQuery.displayOrdered(DownloadListQuery.visible(items, keyword: "", artist: nil))
        let paged = DownloadListPaging.page(full, limit: 8)
        XCTAssertEqual(paged.count, 8)
        XCTAssertEqual(full.filter { $0.status == .completed }.count, 50)
        // 播放全部/全选/删除快照用的完整筛选结果不随窗口变化
        XCTAssertEqual(Set(full.map(\.id)), Set(items.map(\.id)))
    }
}
