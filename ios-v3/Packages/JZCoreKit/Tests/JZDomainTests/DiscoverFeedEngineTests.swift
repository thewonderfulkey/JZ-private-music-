import XCTest
import JZCore
@testable import JZDomain

// MARK: - 引擎测试假件

struct DiscoverCall: Equatable, Sendable {
    let id: DiscoverSectionID
    let force: Bool
}

final class DiscoverCallLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [DiscoverCall] = []

    func record(_ id: DiscoverSectionID, force: Bool) {
        lock.lock()
        entries.append(DiscoverCall(id: id, force: force))
        lock.unlock()
    }

    var all: [DiscoverCall] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    var count: Int { all.count }
    func calls(for id: DiscoverSectionID) -> [DiscoverCall] { all.filter { $0.id == id } }
    func count(for id: DiscoverSectionID) -> Int { calls(for: id).count }
    func forces(for id: DiscoverSectionID) -> [Bool] { calls(for: id).map(\.force) }
}

final class DiscoverTestBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) {
        self.value = value
    }

    var current: Value {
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

/// 可控闸门：loader 进入后挂起，测试检查中间快照后再统一放行（不依赖 sleep 计时）。
actor DiscoverLoadGate {
    private var entered = 0
    private var target = 0
    private var released = false
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

    func waitForEntry() async {
        entered += 1
        if entered >= target {
            let waiters = entryWaiters
            entryWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
        if released { return }
        await withCheckedContinuation { continuation in
            if released {
                continuation.resume()
            } else {
                releaseWaiters.append(continuation)
            }
        }
    }

    func awaitEntered(_ count: Int) async {
        target = max(target, count)
        if entered >= target { return }
        await withCheckedContinuation { continuation in
            if entered >= target {
                continuation.resume()
            } else {
                entryWaiters.append(continuation)
            }
        }
    }

    func releaseAll() {
        released = true
        let waiters = releaseWaiters
        releaseWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }
}

/// 并发探针：记录同时在跑的 loader 数峰值（短 hold 让 4 路真正重叠；断言宽松：2 ≤ peak ≤ 4）。
final class DiscoverConcurrencyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var active = 0
    private var peak = 0
    private var entered = 0
    private let hold: Duration

    init(hold: Duration = .milliseconds(40)) {
        self.hold = hold
    }

    func enter() async {
        beginEnter()
        do {
            try await ContinuousClock().sleep(for: hold)
        } catch {
            _ = error
        }
        endEnter()
    }

    private func beginEnter() {
        lock.lock()
        active += 1
        entered += 1
        if active > peak { peak = active }
        lock.unlock()
    }

    private func endEnter() {
        lock.lock()
        active -= 1
        lock.unlock()
    }

    var peakCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return peak
    }

    var enteredCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return entered
    }
}

func discoverTestLoaderResult(_ id: DiscoverSectionID, count: Int = 2)
    -> Result<DiscoverSectionContent, AppFailure> {
    if let content = discoverTestContent(id, count: count) { return .success(content) }
    return .failure(.offline)
}

private func makeLoader(_ id: DiscoverSectionID, log: DiscoverCallLog,
                        handler: @escaping @Sendable (_ force: Bool) async
                            -> Result<DiscoverSectionContent, AppFailure>) -> DiscoverSectionLoader {
    DiscoverSectionLoader(id: id) { force in
        log.record(id, force: force)
        return await handler(force)
    }
}

// MARK: - DiscoverFeedEngineTests（顺序 / 提交 / 零请求 / 跨日 / 前台 / 并发 / 失败隔离）

final class DiscoverFeedEngineTests: XCTestCase {
    private let calendar = discoverTestCalendar()
    private let day1 = discoverTestDate(2026, 12, 15)
    private let day2 = discoverTestDate(2026, 12, 16)
    private let day3 = discoverTestDate(2026, 12, 17)
    private let day1Key = LocalDay(raw: "2026-12-15")
    private let day2Key = LocalDay(raw: "2026-12-16")

    private let contentIDs: [DiscoverSectionID] = [.artists, .newReleases, .kuwoHot, .playlistSquare]
    private let allS1IDs: [DiscoverSectionID] = [
        .artists, .recentPlays, .newReleases, .kuwoHot, .playlistSquare,
    ]

    private func primedToday(_ ids: [DiscoverSectionID], day: LocalDay,
                             count: Int = 2) -> DiscoverPrimedCache {
        var primed: DiscoverPrimedCache = [:]
        for id in ids {
            if let content = discoverTestContent(id, count: count) {
                primed[id] = DiscoverPrimedSection(day: day, content: content)
            }
        }
        return primed
    }

    // MARK: 顺序与首帧

    func testRendersOnlyLoadedSectionsInD09Order() async {
        let log = DiscoverCallLog()
        let clock = DiscoverTestClock(day1)
        let loaders = [DiscoverSectionID.playlistSquare, .kuwoHot, .recentPlays, .artists,
                       .newReleases].map { id in
            makeLoader(id, log: log) { _ in discoverTestLoaderResult(id) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        let ids = await engine.loaderIDs
        XCTAssertEqual(ids, allS1IDs, "乱序 loader → 输出按 D-09 顺序")
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        XCTAssertEqual(snapshot.sections.map(\.sectionID), allS1IDs)
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID), allS1IDs)
        // 未实现的模块没有 loader → 不出现在快照（不占位、无标题）
        for absent in [DiscoverSectionID.banner, .myPlaylists, .neteaseHot, .bilibiliChart] {
            XCTAssertFalse(snapshot.sections.contains { $0.sectionID == absent })
        }
    }

    func testInitialSnapshotUsesPrimedDayAndOrder() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let ids: [DiscoverSectionID] = [.playlistSquare, .artists, .recentPlays, .newReleases,
                                        .kuwoHot]
        let loaders = ids.map { id in
            makeLoader(id, log: log) { _ in discoverTestLoaderResult(id) }
        }
        let artists = discoverTestContent(.artists)!
        let hot = discoverTestContent(.kuwoHot)!
        let primed: DiscoverPrimedCache = [
            .artists: DiscoverPrimedSection(day: day1Key, content: artists),
            .kuwoHot: DiscoverPrimedSection(day: LocalDay(raw: "2026-12-14"), content: hot),
        ]
        let initial = DiscoverFeedEngine.initialSnapshot(loaderIDs: ids, primed: primed)
        XCTAssertEqual(initial.sections.map(\.sectionID), allS1IDs)
        let byID = Dictionary(uniqueKeysWithValues: initial.sections.map { ($0.sectionID, $0) })
        XCTAssertEqual(byID[.artists]?.state, .loaded(artists))
        XCTAssertEqual(byID[.artists]?.display, .content(notice: nil))
        XCTAssertEqual(byID[.kuwoHot]?.state, .loaded(hot), "旧日缓存首帧也先显示内容")
        XCTAssertEqual(byID[.kuwoHot]?.display, .content(notice: nil))
        XCTAssertEqual(byID[.recentPlays]?.state, .loading)
        XCTAssertEqual(byID[.recentPlays]?.display, .hidden, "个性化 loading 隐藏，不露骨架")
        XCTAssertEqual(byID[.newReleases]?.state, .loading)
        XCTAssertEqual(byID[.newReleases]?.display, .skeleton)
        XCTAssertEqual(byID[.playlistSquare]?.display, .skeleton)
        XCTAssertEqual(initial.visibleSections.map(\.sectionID),
                       [.artists, .newReleases, .kuwoHot, .playlistSquare])

        // 引擎初值与 initialSnapshot 一致（AppContainer 首帧同步取初值）
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)
        let snapshot = await engine.snapshot()
        XCTAssertEqual(snapshot, initial)

        // primed 内容与 key 不一致 → 不展示错内容（按未命中 loading）
        let mismatched: DiscoverPrimedCache = [
            .artists: DiscoverPrimedSection(day: day1Key, content: hot),
        ]
        let fallback = DiscoverFeedEngine.initialSnapshot(loaderIDs: [.artists], primed: mismatched)
        XCTAssertEqual(fallback.sections.first?.state, .loading)
        XCTAssertEqual(fallback.sections.first?.display, .skeleton)

        // 只输出带 loader 的 section
        let onlyArtists = DiscoverFeedEngine.initialSnapshot(loaderIDs: [.artists], primed: primed)
        XCTAssertEqual(onlyArtists.sections.map(\.sectionID), [.artists])
    }

    // MARK: 每日缓存（FR-HOME-005）

    func testSameDayCacheSkipsFetchAndPrimes() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let primed = primedToday(contentIDs, day: day1Key)
        let recent = discoverTestContent(.recentPlays)!
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                id == .recentPlays ? .success(recent) : discoverTestLoaderResult(id)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)

        // 首帧直接有内容、不闪骨架；未 primed 的本地 section 按策略隐藏
        let initial = await engine.snapshot()
        let initialByID = Dictionary(uniqueKeysWithValues: initial.sections.map { ($0.sectionID, $0) })
        for id in contentIDs {
            XCTAssertEqual(initialByID[id]?.display, .content(notice: nil), "\(id) 首帧应有内容")
            XCTAssertEqual(initialByID[id]?.state, .loaded(discoverTestContent(id)!))
        }
        XCTAssertEqual(initialByID[.recentPlays]?.display, .hidden)
        XCTAssertEqual(initial.visibleSections.map(\.sectionID), contentIDs)

        // 同日自动加载：远程零请求（不写 pub/rn=1 探测）；本地重读一次
        await engine.loadIfNeeded()
        let calls = log.all
        XCTAssertEqual(calls.filter { $0.id != .recentPlays }.count, 0, "同日缓存命中 → 零请求")
        XCTAssertEqual(log.forces(for: .recentPlays), [false], "本地 section 每次重读")
        let loaded = await engine.snapshot()
        XCTAssertEqual(loaded.visibleSections.map(\.sectionID), allS1IDs)
        XCTAssertEqual(loaded.sections.first { $0.sectionID == .recentPlays }?.state,
                       .loaded(recent))

        // 同日回前台 / 再 loadIfNeeded：远程仍零请求，本地重读
        await engine.handleForeground()
        await engine.loadIfNeeded()
        XCTAssertEqual(log.all.filter { $0.id != .recentPlays }.count, 0)
        XCTAssertEqual(log.count(for: .recentPlays), 3)
    }

    func testOldDayCacheRefetchesAndKeepsContentOnFailure() async {
        let clock = DiscoverTestClock(day2)
        let oldArtists = DiscoverSectionContent.artists(discoverTestArtistsPage(count: 2))
        let oldHot = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 2))
        let primed: DiscoverPrimedCache = [
            .artists: DiscoverPrimedSection(day: day1Key, content: oldArtists),
            .kuwoHot: DiscoverPrimedSection(day: day1Key, content: oldHot),
        ]
        let newHot = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 5))
        let square = DiscoverSectionContent.playlistSquare(discoverTestSquarePage(count: 2, total: 9))
        let recent = DiscoverSectionContent.recentPlays([discoverTestTrack(7)])
        let log = DiscoverCallLog()
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                switch id {
                case .artists: return .failure(.offline)
                case .kuwoHot: return .success(newHot)
                case .newReleases: return .failure(.timeout)
                case .playlistSquare: return .success(square)
                case .recentPlays: return .success(recent)
                default: return .failure(.offline)
                }
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        let byID = Dictionary(uniqueKeysWithValues: snapshot.sections.map { ($0.sectionID, $0) })

        // 旧日内容 + 重取失败 → 保留旧内容 + stale + 非阻塞提示
        XCTAssertEqual(byID[.artists]?.state, .stale(oldArtists, .offline))
        XCTAssertEqual(byID[.artists]?.display, .content(notice: FailureCopy.discoverStaleNotice))
        XCTAssertEqual(byID[.artists]?.content, oldArtists, "旧日缓存内容不得被清空")
        // 重取成功 → 换新内容
        XCTAssertEqual(byID[.kuwoHot]?.state, .loaded(newHot))
        XCTAssertEqual(byID[.kuwoHot]?.display, .content(notice: nil))
        // 无缓存失败 → 失败行 + 重试
        XCTAssertEqual(byID[.newReleases]?.state, .failed(.timeout))
        XCTAssertEqual(byID[.newReleases]?.display,
                       .failure(reason: FailureCopy.message(for: .timeout)))
        XCTAssertNil(byID[.newReleases]?.content)
        // 其他块不受影响
        XCTAssertEqual(byID[.playlistSquare]?.state, .loaded(square))
        XCTAssertEqual(byID[.recentPlays]?.state, .loaded(recent))
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID), allS1IDs)
        XCTAssertEqual(log.count, 5)
        XCTAssertTrue(log.all.allSatisfy { !$0.force }, "自动加载 force=false")
        XCTAssertEqual(log.forces(for: .artists), [false])

        // 同日回前台：远程失败尝试已记 attemptedDay → 不再自动取；本地重读
        await engine.handleForeground()
        XCTAssertEqual(log.count(for: .artists), 1)
        XCTAssertEqual(log.count(for: .kuwoHot), 1)
        XCTAssertEqual(log.count(for: .recentPlays), 2)
        let afterForeground = await engine.snapshot()
        XCTAssertEqual(afterForeground.sections.first { $0.sectionID == .artists }?.state,
                       .stale(oldArtists, .offline), "回前台不自动重取 → 旧内容+提示保持")
    }

    func testForegroundSameDayNoFetchCrossDayFetch() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let primed = primedToday(contentIDs, day: day1Key)
        let boxes: [DiscoverSectionID: DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>] =
            Dictionary(uniqueKeysWithValues: contentIDs.map { id in
                (id, DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>(
                    .success(discoverTestContent(id, count: 2)!)))
            })
        let recentBox = DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>(
            .success(discoverTestContent(.recentPlays, count: 2)!))
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                if id == .recentPlays { return recentBox.current }
                return boxes[id]?.current ?? .failure(.offline)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)

        // 同日：缓存命中 → 零请求；本地重读
        await engine.loadIfNeeded()
        await engine.handleForeground()
        XCTAssertEqual(log.all.filter { $0.id != .recentPlays }.count, 0)
        XCTAssertEqual(log.forces(for: .recentPlays), [false, false])

        // 跨日：回前台重取（有旧内容保留；成功→loaded 新内容）
        for id in contentIDs {
            boxes[id]?.current = .success(discoverTestContent(id, count: 4)!)
        }
        recentBox.current = .success(discoverTestContent(.recentPlays, count: 4)!)
        clock.now = day2
        await engine.handleForeground()
        XCTAssertEqual(log.all.filter { $0.id != .recentPlays }.count, 4, "跨日回前台每块取一次")
        XCTAssertEqual(log.forces(for: .artists), [false])
        XCTAssertEqual(log.forces(for: .kuwoHot), [false])
        let day2Snapshot = await engine.snapshot()
        for id in contentIDs {
            XCTAssertEqual(day2Snapshot.sections.first { $0.sectionID == id }?.content,
                           discoverTestContent(id, count: 4), "\(id) 跨日重取后换新内容")
        }
        // 同日再次回前台：attemptedDay == today → 跳过
        await engine.handleForeground()
        XCTAssertEqual(log.all.filter { $0.id != .recentPlays }.count, 4)

        // 再跨一天：loadIfNeeded 也要重取（cachedDay/attemptedDay 均为昨日）
        for id in contentIDs {
            boxes[id]?.current = .success(discoverTestContent(id, count: 5)!)
        }
        clock.now = day3
        await engine.loadIfNeeded()
        XCTAssertEqual(log.all.filter { $0.id != .recentPlays }.count, 8)
        let day3Snapshot = await engine.snapshot()
        for id in contentIDs {
            XCTAssertEqual(day3Snapshot.sections.first { $0.sectionID == id }?.content,
                           discoverTestContent(id, count: 5), "\(id) 跨日 loadIfNeeded 重取")
        }
        await engine.loadIfNeeded()
        XCTAssertEqual(log.all.filter { $0.id != .recentPlays }.count, 8, "同日第二次不重取")
    }

    func testFailureNotCached() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in .failure(.offline) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        for id in contentIDs {
            let section = snapshot.sections.first { $0.sectionID == id }!
            XCTAssertEqual(section.state, .failed(.offline))
            XCTAssertEqual(section.display, .failure(reason: FailureCopy.message(for: .offline)))
            XCTAssertNil(section.content, "失败不得伪造内容")
        }
        let recent = snapshot.sections.first { $0.sectionID == .recentPlays }!
        XCTAssertEqual(recent.state, .failed(.offline))
        XCTAssertEqual(recent.display, .hidden, "个性化失败隐藏")
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID), contentIDs)

        // 同日再自动加载 / 回前台：失败尝试也算当天一次 → 远程零请求，本地重读
        await engine.loadIfNeeded()
        await engine.handleForeground()
        XCTAssertEqual(log.count(for: .artists), 1)
        XCTAssertEqual(log.count(for: .recentPlays), 3)
        XCTAssertEqual(log.count, 7)

        // 跨日：失败没有被当成今日缓存 → 可再次自动取
        clock.now = day2
        await engine.loadIfNeeded()
        XCTAssertEqual(log.count(for: .artists), 2)
        XCTAssertEqual(log.count(for: .kuwoHot), 2)
        XCTAssertEqual(log.forces(for: .artists), [false, false])
        let again = await engine.snapshot()
        XCTAssertEqual(again.sections.first { $0.sectionID == .artists }?.state, .failed(.offline))
    }

    // MARK: 取消语义（离开页面 / 取消任务不得写成失败，也不得污染 attemptedDay）

    func testCancelledLoadDoesNotPoisonAttemptedDay() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let box = DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>(
            .failure(.cancelled))
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                if id == .kuwoHot { return box.current }
                return discoverTestLoaderResult(id)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)

        // 首次：loader 返回 .failure(.cancelled) → 不写 failed、保持 .loading（不是失败行）
        await engine.loadIfNeeded()
        let first = await engine.snapshot()
        let hotFirst = first.sections.first { $0.sectionID == .kuwoHot }!
        XCTAssertEqual(hotFirst.state, .loading, "取消不得写成 failed")
        XCTAssertEqual(hotFirst.display, .skeleton, "取消后无内容按 loading 显示，不露失败行")
        XCTAssertNil(hotFirst.content)
        XCTAssertEqual(log.count(for: .kuwoHot), 1)

        // attemptedDay 已清：同一天下一次 loadIfNeeded 仍会重试并成功
        box.current = .success(discoverTestContent(.kuwoHot, count: 5)!)
        await engine.loadIfNeeded()
        let second = await engine.snapshot()
        let hotSecond = second.sections.first { $0.sectionID == .kuwoHot }!
        XCTAssertEqual(hotSecond.state, .loaded(discoverTestContent(.kuwoHot, count: 5)!))
        XCTAssertEqual(hotSecond.display, .content(notice: nil))
        XCTAssertEqual(log.forces(for: .kuwoHot), [false, false], "第二次必须真的重试")
        XCTAssertEqual(log.count(for: .kuwoHot), 2)
        XCTAssertEqual(log.count(for: .artists), 1, "其他成功块不因取消被重取")
        XCTAssertEqual(log.count(for: .recentPlays), 2, "本地每次都重读")
    }

    func testCancelledLoadKeepsOldContentWithoutStaleNotice() async {
        let clock = DiscoverTestClock(day2)
        let old = discoverTestContent(.kuwoHot, count: 2)!
        let primed: DiscoverPrimedCache = [
            .kuwoHot: DiscoverPrimedSection(day: day1Key, content: old),
        ]
        let log = DiscoverCallLog()
        let box = DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>(
            .failure(.cancelled))
        let engine = DiscoverFeedEngine(
            loaders: [makeLoader(.kuwoHot, log: log) { _ in box.current }],
            primed: primed, now: { clock.now }, calendar: calendar)

        // 旧内容 + 跨日重取被取消 → 保持 .loaded（不标 stale、不露提示）
        await engine.loadIfNeeded()
        let first = await engine.snapshot().sections.first!
        XCTAssertEqual(first.state, .loaded(old), "取消不得把旧内容标成 stale")
        XCTAssertEqual(first.display, .content(notice: nil), "取消不露 stale 提示")
        XCTAssertEqual(first.content, old)

        // attemptedDay 已清 → 同日可重试成功；随后强制重试被取消也不覆盖新内容
        let fresh = discoverTestContent(.kuwoHot, count: 4)!
        box.current = .success(fresh)
        await engine.loadIfNeeded()
        let retried = await engine.snapshot().sections.first!
        XCTAssertEqual(retried.state, .loaded(fresh))

        box.current = .failure(.cancelled)
        await engine.retry(.kuwoHot)
        let afterRetryCancel = await engine.snapshot().sections.first!
        XCTAssertEqual(afterRetryCancel.state, .loaded(fresh), "强制重试取消也不得写 stale")
        XCTAssertEqual(afterRetryCancel.display, .content(notice: nil))
        XCTAssertEqual(log.forces(for: .kuwoHot), [false, false, true])
    }

    func testPreCancelledLoadDoesNotPoisonAttemptedDay() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in discoverTestLoaderResult(id) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)

        // 任务一开始就取消（尚未启动任何 loader）：预记的 attemptedDay 必须回滚
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await engine.loadIfNeeded()
        }
        await task.value
        XCTAssertEqual(log.count, 0, "已取消的任务不得启动 loader")
        let cancelled = await engine.snapshot()
        XCTAssertTrue(cancelled.sections.allSatisfy { $0.state == .loading })

        // 同日再自动加载：attemptedDay 未被污染 → 正常取数并成功
        await engine.loadIfNeeded()
        XCTAssertEqual(log.count, 5)
        let loaded = await engine.snapshot()
        for section in loaded.sections {
            if case .loaded = section.state { continue }
            XCTFail("\(section.sectionID) 应已加载，实际 \(section.state)")
        }
    }

    func testCancelledTaskDoesNotPoisonAttemptedDay() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let gate = DiscoverLoadGate()
        let fresh = discoverTestContent(.kuwoHot, count: 5)!
        // 取消后适配器可能映射成 .cancelled 或其它基础失败；引擎按 Task.isCancelled 一律当取消。
        let loader = makeLoader(.kuwoHot, log: log) { _ in
            await gate.waitForEntry()
            return Task.isCancelled ? .failure(.offline) : .success(fresh)
        }
        let engine = DiscoverFeedEngine(loaders: [loader], primed: [:], now: { clock.now },
                                        calendar: calendar)

        let task = Task { await engine.loadIfNeeded() }
        await gate.awaitEntered(1)
        task.cancel()
        await gate.releaseAll()
        await task.value
        let cancelled = await engine.snapshot().sections.first!
        XCTAssertEqual(cancelled.state, .loading, "整轮任务取消不得落成 failed")
        XCTAssertEqual(cancelled.display, .skeleton)
        XCTAssertEqual(log.count(for: .kuwoHot), 1)

        // 下一次 loadIfNeeded 仍会重试并成功
        await engine.loadIfNeeded()
        let retried = await engine.snapshot().sections.first!
        XCTAssertEqual(retried.state, .loaded(fresh))
        XCTAssertEqual(retried.display, .content(notice: nil))
        XCTAssertEqual(log.forces(for: .kuwoHot), [false, false])
    }

    // MARK: 下拉刷新 / 重试（FR-HOME-004）

    func testRefreshAllRefetchesEverySection() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let gate = DiscoverLoadGate()
        let primed = primedToday(allS1IDs, day: day1Key, count: 2)
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                await gate.waitForEntry()
                return .success(discoverTestContent(id, count: 5)!)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)
        let initial = await engine.snapshot()
        XCTAssertEqual(initial.visibleSections.count, 5)

        async let refresh: Void = engine.refreshAll()
        await gate.awaitEntered(4)
        // 刷新中：不清空、不切骨架（仍显示旧内容）
        let mid = await engine.snapshot()
        XCTAssertEqual(mid.sections.count, 5)
        for section in mid.sections {
            XCTAssertEqual(section.state, .loaded(discoverTestContent(section.sectionID, count: 2)!),
                           "\(section.sectionID) 刷新中保留旧内容")
            XCTAssertEqual(section.display, .content(notice: nil),
                           "\(section.sectionID) 刷新中不切骨架/不清空")
        }
        await gate.releaseAll()
        await refresh

        let after = await engine.snapshot()
        for section in after.sections {
            XCTAssertEqual(section.state, .loaded(discoverTestContent(section.sectionID, count: 5)!),
                           "\(section.sectionID) 刷新后换新内容")
            XCTAssertEqual(section.display, .content(notice: nil))
        }
        XCTAssertEqual(log.count, 5, "全部 loader 都重取（含本地最近）")
        XCTAssertTrue(log.all.allSatisfy { $0.force }, "refreshAll 一律 force=true")
        for id in allS1IDs {
            XCTAssertEqual(log.count(for: id), 1)
        }
    }

    func testRefreshFailureKeepsOldContentAndNotice() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let primed = primedToday(allS1IDs, day: day1Key, count: 2)
        let failures: [DiscoverSectionID: AppFailure] = [
            .artists: .offline, .newReleases: .timeout, .kuwoHot: .httpStatus(500),
            .playlistSquare: .decodeFailed, .recentPlays: .offline,
        ]
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in .failure(failures[id] ?? .offline) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)
        await engine.refreshAll()
        let snapshot = await engine.snapshot()
        for id in allS1IDs {
            let old = discoverTestContent(id, count: 2)!
            let section = snapshot.sections.first { $0.sectionID == id }!
            XCTAssertEqual(section.state, .stale(old, failures[id]!), "\(id) 刷新失败保留旧内容")
            XCTAssertEqual(section.content, old, "\(id) 旧内容原样保留")
            XCTAssertEqual(section.display, .content(notice: FailureCopy.discoverStaleNotice),
                           "\(id) 旧内容 + 非阻塞提示")
        }
        XCTAssertEqual(snapshot.visibleSections.count, 5, "旧内容块仍可见，不隐藏")
        XCTAssertEqual(log.count, 5)
        XCTAssertTrue(log.all.allSatisfy { $0.force })
        XCTAssertEqual(log.count(for: .artists), 1)

        // 刷新失败后同日回前台：当日已缓存/已取 → 不再自动重取（不反复打网络）
        await engine.handleForeground()
        XCTAssertEqual(log.count(for: .artists), 1)
        XCTAssertEqual(log.count(for: .kuwoHot), 1)
        XCTAssertEqual(log.count(for: .recentPlays), 2, "本地仍重读")
    }

    func testRetryRecoversSection() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let oldHot = discoverTestContent(.kuwoHot, count: 2)!
        let newHot = discoverTestContent(.kuwoHot, count: 5)!
        let hotBox = DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>(
            .failure(.timeout))
        let primed: DiscoverPrimedCache = [
            .kuwoHot: DiscoverPrimedSection(day: day1Key, content: oldHot),
        ]
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                if id == .kuwoHot { return hotBox.current }
                return discoverTestLoaderResult(id)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)

        // 单块重试失败：保留旧内容 → stale + notice
        await engine.retry(.kuwoHot)
        let failed = await engine.snapshot()
        let failedSection = failed.sections.first { $0.sectionID == .kuwoHot }!
        XCTAssertEqual(failedSection.state, .stale(oldHot, .timeout))
        XCTAssertEqual(failedSection.display, .content(notice: FailureCopy.discoverStaleNotice))
        XCTAssertEqual(log.forces(for: .kuwoHot), [true], "retry 必须 force=true")
        XCTAssertEqual(log.count, 1, "单块重试不碰其他块")

        // 重试成功：换新内容、提示消失
        hotBox.current = .success(newHot)
        await engine.retry(.kuwoHot)
        let recovered = await engine.snapshot()
        let okSection = recovered.sections.first { $0.sectionID == .kuwoHot }!
        XCTAssertEqual(okSection.state, .loaded(newHot))
        XCTAssertEqual(okSection.display, .content(notice: nil))
        XCTAssertEqual(log.forces(for: .kuwoHot), [true, true])
        XCTAssertEqual(log.count, 2)

        // 未知/无 loader 的 id：无操作
        await engine.retry(.banner)
        XCTAssertEqual(log.count, 2)
    }

    func testSingleSectionFailureIsolated() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let hotBox = DiscoverTestBox<Result<DiscoverSectionContent, AppFailure>>(
            .failure(.offline))
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in
                if id == .kuwoHot { return hotBox.current }
                return discoverTestLoaderResult(id)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        let byID = Dictionary(uniqueKeysWithValues: snapshot.sections.map { ($0.sectionID, $0) })
        XCTAssertEqual(byID[.kuwoHot]?.state, .failed(.offline))
        XCTAssertEqual(byID[.kuwoHot]?.display,
                       .failure(reason: FailureCopy.message(for: .offline)))
        for id in [DiscoverSectionID.artists, .newReleases, .playlistSquare, .recentPlays] {
            XCTAssertEqual(byID[id]?.state, .loaded(discoverTestContent(id)!),
                           "\(id) 不受 kuwoHot 失败影响")
        }
        XCTAssertEqual(snapshot.visibleSections.count, 5)

        // 重试单块恢复：其他块不再被调用
        hotBox.current = .success(discoverTestContent(.kuwoHot, count: 5)!)
        await engine.retry(.kuwoHot)
        let recovered = await engine.snapshot()
        XCTAssertEqual(recovered.sections.first { $0.sectionID == .kuwoHot }?.state,
                       .loaded(discoverTestContent(.kuwoHot, count: 5)!))
        XCTAssertEqual(recovered.sections.first { $0.sectionID == .kuwoHot }?.display,
                       .content(notice: nil))
        for id in [DiscoverSectionID.artists, .newReleases, .playlistSquare, .recentPlays] {
            XCTAssertEqual(log.count(for: id), 1, "\(id) 只加载过一次")
        }
        XCTAssertEqual(log.count(for: .kuwoHot), 2)
    }

    func testFailureDoesNotFakeContent() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in .failure(.offline) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        for id in contentIDs {
            let section = snapshot.sections.first { $0.sectionID == id }!
            XCTAssertEqual(section.state, .failed(.offline), "\(id) 失败就是失败态")
            XCTAssertNil(section.content, "\(id) 失败不得塞假内容")
            XCTAssertEqual(section.display, .failure(reason: FailureCopy.message(for: .offline)))
        }
        XCTAssertEqual(snapshot.sections.first { $0.sectionID == .recentPlays }?.display, .hidden)
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID), contentIDs)
    }

    // MARK: 空内容 → 策略表（S1-2）

    func testEmptyContentUsesDisplayPolicy() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let emptyContent: [DiscoverSectionID: DiscoverSectionContent] = [
            .artists: .artists(ArtistPage(total: 0, items: [])),
            .newReleases: .newReleases([]),
            .kuwoHot: .kuwoHot(KuwoChartPage(publishedDate: nil, songs: [])),
            .playlistSquare: .playlistSquare(PlaylistSquarePage(total: 0, items: [])),
            .recentPlays: .recentPlays([]),
        ]
        let loaders = allS1IDs.map { id in
            makeLoader(id, log: log) { _ in .success(emptyContent[id]!) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        let byID = Dictionary(uniqueKeysWithValues: snapshot.sections.map { ($0.sectionID, $0) })
        for id in contentIDs {
            XCTAssertEqual(byID[id]?.state, .loaded(emptyContent[id]!), "\(id) 空内容仍是成功态")
            XCTAssertEqual(byID[id]?.display, .failure(reason: FailureCopy.discoverEmpty),
                           "\(id) 内容型空 → 失败行 + 重试")
        }
        XCTAssertEqual(byID[.recentPlays]?.state, .loaded(emptyContent[.recentPlays]!))
        XCTAssertEqual(byID[.recentPlays]?.display, .hidden, "个性化空 → 隐藏")
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID), contentIDs)

        // 空成功也算当天已取：回前台不反复打网络
        await engine.handleForeground()
        for id in contentIDs {
            XCTAssertEqual(log.count(for: id), 1, "\(id) 空成功不反复请求")
        }
        XCTAssertEqual(log.count(for: .recentPlays), 2)
    }

    func testSectionMismatchTreatedAsFailure() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let wrongContent = discoverTestContent(.artists)!
        let mismatch = AppFailure.unknown("discover-section-mismatch")
        let loaders = [
            makeLoader(.kuwoHot, log: log) { _ in .success(wrongContent) },
        ]
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        let section = snapshot.sections.first { $0.sectionID == .kuwoHot }!
        XCTAssertEqual(section.state, .failed(mismatch), "loader 返回错块 → 视为失败")
        XCTAssertNil(section.content)
        XCTAssertEqual(section.display, .failure(reason: FailureCopy.message(for: mismatch)))

        // 有旧内容时错块也只按失败处理：保留旧内容 + 提示，不把错块内容写进本块
        let oldHot = discoverTestContent(.kuwoHot)!
        let primed: DiscoverPrimedCache = [
            .kuwoHot: DiscoverPrimedSection(day: day1Key, content: oldHot),
        ]
        let engine2 = DiscoverFeedEngine(
            loaders: [makeLoader(.kuwoHot, log: log) { _ in .success(wrongContent) }],
            primed: primed, now: { clock.now }, calendar: calendar)
        await engine2.retry(.kuwoHot)
        let snapshot2 = await engine2.snapshot()
        let section2 = snapshot2.sections.first { $0.sectionID == .kuwoHot }!
        XCTAssertEqual(section2.state, .stale(oldHot, mismatch))
        XCTAssertEqual(section2.content, oldHot, "错块内容不得覆盖本块旧内容")
        XCTAssertEqual(section2.display, .content(notice: FailureCopy.discoverStaleNotice))
    }

    // MARK: 快照流 / 并发

    func testUpdatesStreamYieldsInitialAndChanges() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let primed = primedToday([.artists], day: day1Key)
        let ids: [DiscoverSectionID] = [.artists, .recentPlays, .kuwoHot]
        let loaders = ids.map { id in
            makeLoader(id, log: log) { _ in discoverTestLoaderResult(id) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: primed, now: { clock.now },
                                        calendar: calendar)
        let initial = await engine.snapshot()
        let stream = await engine.updates()
        var iterator = stream.makeAsyncIterator()
        let first = await iterator.next()
        XCTAssertEqual(first, initial, "订阅先立刻收到当前快照")

        await engine.loadIfNeeded()
        let second = await iterator.next()
        let third = await iterator.next()
        let final = await engine.snapshot()
        XCTAssertNotNil(second)
        XCTAssertNotEqual(second, first, "每块完成即 yield 中间快照")
        XCTAssertEqual(third, final, "最后一条等于最新快照")
        XCTAssertEqual(final.sections.first { $0.sectionID == .artists }?.state,
                       .loaded(discoverTestContent(.artists)!))
        XCTAssertEqual(final.sections.first { $0.sectionID == .kuwoHot }?.state,
                       .loaded(discoverTestContent(.kuwoHot)!))
        XCTAssertEqual(final.sections.first { $0.sectionID == .recentPlays }?.state,
                       .loaded(discoverTestContent(.recentPlays)!))
        // 中间快照：两块里恰有一块已 loaded、另一块仍 loading
        let midSections = second?.sections ?? []
        let loadedCount = midSections.filter {
            if case .loaded = $0.state { return true }
            return false
        }.count
        XCTAssertEqual(loadedCount, 2, "artists(primed) + 先完成的一块")

        // 迟到的订阅者也立刻拿到当前快照
        let lateStream = await engine.updates()
        var lateIterator = lateStream.makeAsyncIterator()
        let lateFirst = await lateIterator.next()
        XCTAssertEqual(lateFirst, final)
    }

    func testLocalSectionReloadKeepsContentWhileLoading() async {
        let clock = DiscoverTestClock(day1)
        let gate = DiscoverLoadGate()
        let oldRecent = DiscoverSectionContent.recentPlays([discoverTestTrack(1)])
        let newRecent = DiscoverSectionContent.recentPlays([
            discoverTestTrack(2), discoverTestTrack(3),
        ])
        let primed: DiscoverPrimedCache = [
            .recentPlays: DiscoverPrimedSection(day: day1Key, content: oldRecent),
        ]
        let loader = DiscoverSectionLoader(id: .recentPlays) { _ in
            await gate.waitForEntry()
            return .success(newRecent)
        }
        let engine = DiscoverFeedEngine(loaders: [loader], primed: primed, now: { clock.now },
                                        calendar: calendar)
        let initial = await engine.snapshot()
        XCTAssertEqual(initial.sections.first?.state, .loaded(oldRecent))

        async let load: Void = engine.loadIfNeeded()
        await gate.awaitEntered(1)
        let mid = await engine.snapshot()
        XCTAssertEqual(mid.sections.first?.state, .loaded(oldRecent), "本地重读期间保留旧内容")
        XCTAssertEqual(mid.sections.first?.display, .content(notice: nil), "不切骨架/不闪空")
        await gate.releaseAll()
        await load
        let final = await engine.snapshot()
        XCTAssertEqual(final.sections.first?.state, .loaded(newRecent))
    }

    func testConcurrentLoadsCappedAtFour() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let probe = DiscoverConcurrencyProbe(hold: .milliseconds(40))
        let ids: [DiscoverSectionID] = [
            .playlistSquare, .banner, .artists, .recentPlays, .newReleases, .kuwoHot,
            .neteaseHot, .bilibiliChart,
        ]
        let loaders = ids.map { id in
            makeLoader(id, log: log) { _ in
                await probe.enter()
                if let content = discoverTestContent(id) { return .success(content) }
                return .failure(.offline)
            }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        await engine.loadIfNeeded()
        let firstPeak = probe.peakCount
        let firstEntered = probe.enteredCount
        XCTAssertEqual(firstEntered, 8, "所有 loader 都要跑到")
        XCTAssertGreaterThan(firstPeak, 1, "必须真有并发（>1），否则分块/信号量失效")
        XCTAssertLessThanOrEqual(firstPeak, DiscoverLimits.maxConcurrentLoads,
                                 "并发不得超过 maxConcurrentLoads=4")
        XCTAssertEqual(log.count(for: .recentPlays), 1)
        XCTAssertEqual(log.forces(for: .recentPlays), [false])

        await engine.refreshAll()
        let secondPeak = probe.peakCount
        let secondEntered = probe.enteredCount
        XCTAssertEqual(secondEntered, 16, "refreshAll 也把 8 个 loader 全跑一遍")
        XCTAssertGreaterThan(secondPeak, 1)
        XCTAssertLessThanOrEqual(secondPeak, DiscoverLimits.maxConcurrentLoads)
        XCTAssertEqual(log.count, 16)
        XCTAssertEqual(log.all.suffix(8).filter { $0.force }.count, 8, "refreshAll 全部 force=true")
        let snapshot = await engine.snapshot()
        XCTAssertEqual(snapshot.sections.map(\.sectionID), DiscoverPolicies.ordered(ids))
        XCTAssertEqual(snapshot.sections.count, 8)
    }

    // MARK: - S2：全模块顺序 / Banner / 网易 / B 站 / 子行

    private var allS2IDs: [DiscoverSectionID] {
        [.banner, .artists, .recentPlays, .newReleases, .kuwoHot,
         .neteaseHot, .bilibiliChart, .playlistSquare]
    }

    func testFullD09OrderWithS2LoadersAndMyPlaylistsAbsent() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let loaders = allS2IDs.reversed().map { id in
            makeLoader(id, log: log) { _ in discoverTestLoaderResult(id) }
        }
        let engine = DiscoverFeedEngine(loaders: loaders, primed: [:], now: { clock.now },
                                        calendar: calendar)
        let output = await engine.loaderIDs
        XCTAssertEqual(output, allS2IDs, "S2 全量 section 按 D-09 输出（我的歌单无 IMP 无 loader）")
        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        XCTAssertEqual(snapshot.sections.map(\.sectionID), allS2IDs)
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID), allS2IDs)
        XCTAssertFalse(snapshot.sections.contains { $0.sectionID == .myPlaylists },
                       "我的歌单无 IMP：不出现、不占位、无标题")
        XCTAssertEqual(DiscoverPolicies.ordered(allS2IDs + [.myPlaylists]),
                       DiscoverSectionID.allCases,
                       "若未来接 IMP：唯一顺序仍由 D-09 策略表给出（我的歌单位于最近之后/最新之前）")
    }

    func testBannerEmptyOrFailureHiddenAndStaleKeepsContent() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()

        let emptyLoader = makeLoader(.banner, log: log) { _ in .success(.banner([])) }
        let emptyEngine = DiscoverFeedEngine(loaders: [emptyLoader], primed: [:],
                                             now: { clock.now }, calendar: calendar)
        await emptyEngine.loadIfNeeded()
        let emptySnap = await emptyEngine.snapshot()
        XCTAssertEqual(emptySnap.sections.first?.display, .hidden, "Banner 空 → 隐藏（不占位、不造假）")
        XCTAssertTrue(emptySnap.visibleSections.isEmpty)

        let failing = makeLoader(.banner, log: log) { _ in .failure(.offline) }
        let failEngine = DiscoverFeedEngine(loaders: [failing], primed: [:],
                                            now: { clock.now }, calendar: calendar)
        await failEngine.loadIfNeeded()
        let failSnap = await failEngine.snapshot()
        XCTAssertEqual(failSnap.sections.first?.display, .hidden, "Banner 无缓存失败 → 隐藏（不露失败行）")
        XCTAssertTrue(failSnap.visibleSections.isEmpty)

        // 有旧 Banner：跨日刷新失败 → 旧 Banner + 提示（不清空）
        let oldBanner = discoverTestBannerItems(count: 2)
        let primed: DiscoverPrimedCache = [
            .banner: DiscoverPrimedSection(day: day1Key, content: .banner(oldBanner)),
        ]
        let clock2 = DiscoverTestClock(day2)
        let staleEngine = DiscoverFeedEngine(loaders: [failing], primed: primed,
                                             now: { clock2.now }, calendar: calendar)
        await staleEngine.loadIfNeeded()
        let staleSnap = await staleEngine.snapshot()
        XCTAssertEqual(staleSnap.sections.first?.state, .stale(.banner(oldBanner), .offline))
        XCTAssertEqual(staleSnap.sections.first?.display,
                       .content(notice: FailureCopy.discoverStaleNotice))
    }

    func testBiliHiddenOnNoCacheFailureAndStaleKeepsOldContent() async {
        let clock = DiscoverTestClock(day1)
        let log = DiscoverCallLog()
        let failing = makeLoader(.bilibiliChart, log: log) { _ in .failure(.offline) }

        // 加载中隐藏（D-14：不露骨架）
        let loadingEngine = DiscoverFeedEngine(loaders: [failing], primed: [:],
                                               now: { clock.now }, calendar: calendar)
        let loadingSnap = await loadingEngine.snapshot()
        XCTAssertEqual(loadingSnap.sections.first?.display, .hidden, "B 站加载中隐藏")

        // 无缓存失败 → 整块隐藏（D-14；无失败行/无标题/无占位）
        await loadingEngine.loadIfNeeded()
        let failSnap = await loadingEngine.snapshot()
        XCTAssertEqual(failSnap.sections.first?.state, .failed(.offline))
        XCTAssertEqual(failSnap.sections.first?.display, .hidden, "B 站无缓存失败整块隐藏")
        XCTAssertTrue(failSnap.visibleSections.isEmpty)

        // 有旧内容 + 跨日刷新失败 → 保留旧块 + 提示（FR-HOME-002/004；不露失败行）
        let oldPage = discoverTestBiliPage(count: 4)
        let primed: DiscoverPrimedCache = [
            .bilibiliChart: DiscoverPrimedSection(day: day1Key, content: .bilibiliChart(oldPage)),
        ]
        let clock2 = DiscoverTestClock(day2)
        let staleEngine = DiscoverFeedEngine(loaders: [failing], primed: primed,
                                             now: { clock2.now }, calendar: calendar)
        let initial = await staleEngine.snapshot()
        XCTAssertEqual(initial.sections.first?.display, .content(notice: nil), "首帧旧缓存先显示")
        await staleEngine.loadIfNeeded()
        let staleSnap = await staleEngine.snapshot()
        XCTAssertEqual(staleSnap.sections.first?.state, .stale(.bilibiliChart(oldPage), .offline))
        XCTAssertEqual(staleSnap.sections.first?.display,
                       .content(notice: FailureCopy.discoverStaleNotice),
                       "B 站有缓存刷新失败：旧块 + 提示，不清空")
        XCTAssertEqual(staleSnap.visibleSections.first?.content, .bilibiliChart(oldPage))
    }

    private func makeSubRowLoader(_ box: DiscoverTestBox<Int>,
                                  result: @escaping @Sendable (Int) -> Result<[PlaylistSummary], AppFailure>)
        -> DiscoverSubRowLoader {
        DiscoverSubRowLoader(id: .neteasePlaylists) { force in
            box.current += 1
            return result(force ? 1 : 0)
        }
    }

    func testSubRowLoadsSameDaySkipsAndRefreshForces() async {
        let clock = DiscoverTestClock(day1)
        let forces = DiscoverTestBox<[Bool]>([])
        let loader = DiscoverSubRowLoader(id: .neteasePlaylists) { force in
            forces.current.append(force)
            return .success(discoverTestNeteaseSquarePage(count: 2).items)
        }
        let engine = DiscoverFeedEngine(loaders: [], primed: [:], subRowLoaders: [loader],
                                        now: { clock.now }, calendar: calendar)
        let initial = await engine.snapshot()
        XCTAssertEqual(initial.subRows.first?.display, .skeleton, "子行首帧骨架")
        XCTAssertEqual(initial.visibleSubRows.map(\.subRowID), [.neteasePlaylists])

        await engine.loadIfNeeded()
        var snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display, .content(notice: nil))
        XCTAssertEqual(snap.subRows.first?.items, discoverTestNeteaseSquarePage(count: 2).items)
        XCTAssertEqual(forces.current, [false])

        // 同日自动加载/回前台 → 零请求
        await engine.loadIfNeeded()
        await engine.handleForeground()
        XCTAssertEqual(forces.current, [false])

        // 下拉刷新 → force=true，其它 section 不受影响
        await engine.refreshAll()
        XCTAssertEqual(forces.current, [false, true])
        snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display, .content(notice: nil))
    }

    func testSubRowPrimeFirstFrameAndOldDayStale() async {
        let clock = DiscoverTestClock(day2)
        let items = discoverTestNeteaseSquarePage(count: 2).items
        let primedSubRows: DiscoverPrimedSubRows = [
            .neteasePlaylists: DiscoverPrimedSubRow(day: day1Key, items: items),
        ]
        let failing = DiscoverSubRowLoader(id: .neteasePlaylists) { _ in .failure(.offline) }
        let engine = DiscoverFeedEngine(loaders: [], primed: [:],
                                        subRowLoaders: [failing], primedSubRows: primedSubRows,
                                        now: { clock.now }, calendar: calendar)
        // 首帧同步初值：旧日子行也先显示内容（不闪骨架）
        let initial = DiscoverFeedEngine.initialSnapshot(
            loaderIDs: [], primed: [:], subRowIDs: [.neteasePlaylists],
            primedSubRows: primedSubRows)
        XCTAssertEqual(initial.subRows.first?.display, .content(notice: nil))
        XCTAssertEqual(initial.subRows.first?.items, items)
        let engineInitial = await engine.snapshot()
        XCTAssertEqual(engineInitial, initial)

        // 跨日自动加载失败 → 旧子行内容 + 提示（不消失）
        await engine.loadIfNeeded()
        let stale = await engine.snapshot()
        XCTAssertEqual(stale.subRows.first?.display, .content(notice: FailureCopy.discoverStaleNotice))
        XCTAssertEqual(stale.subRows.first?.items, items)

        // 当日 prime → 自动加载零请求、内容不变
        let forces = DiscoverTestBox<Int>(0)
        let todayLoader = DiscoverSubRowLoader(id: .neteasePlaylists) { _ in
            forces.current += 1
            return .success(items)
        }
        let todayPrimed: DiscoverPrimedSubRows = [
            .neteasePlaylists: DiscoverPrimedSubRow(day: day2Key, items: items),
        ]
        let todayEngine = DiscoverFeedEngine(loaders: [], primed: [:],
                                             subRowLoaders: [todayLoader],
                                             primedSubRows: todayPrimed,
                                             now: { clock.now }, calendar: calendar)
        await todayEngine.loadIfNeeded()
        XCTAssertEqual(forces.current, 0, "当日缓存命中 → 子行零请求")
        let todaySnap = await todayEngine.snapshot()
        XCTAssertEqual(todaySnap.subRows.first?.display, .content(notice: nil))
    }

    func testSubRowFailureDismissOnlyFromFailureAndSessionScoped() async {
        let clock = DiscoverTestClock(day1)
        let calls = DiscoverTestBox<Int>(0)
        let loader = DiscoverSubRowLoader(id: .neteasePlaylists) { _ in
            calls.current += 1
            return .failure(.offline)
        }
        let engine = DiscoverFeedEngine(loaders: [], primed: [:], subRowLoaders: [loader],
                                        now: { clock.now }, calendar: calendar)

        // 加载中（非失败行）不能关闭
        await engine.dismissSubRow(.neteasePlaylists)
        var snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display, .skeleton, "非失败行关闭无效")

        // 失败 → 失败行可见（含重试/关闭）
        await engine.loadIfNeeded()
        snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display,
                       .failure(reason: FailureCopy.discoverNeteasePlaylistReason(.offline)))
        XCTAssertEqual(snap.visibleSubRows.count, 1)

        // 关闭 → 本次会话隐藏
        await engine.dismissSubRow(.neteasePlaylists)
        snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display, .hidden)
        XCTAssertTrue(snap.visibleSubRows.isEmpty, "关闭后子行隐藏")

        // 关闭后：刷新/重试/回前台都不复活、也不再请求
        let callsBefore = calls.current
        await engine.refreshAll()
        await engine.retrySubRow(.neteasePlaylists)
        await engine.loadIfNeeded()
        await engine.handleForeground()
        snap = await engine.snapshot()
        XCTAssertTrue(snap.visibleSubRows.isEmpty, "关闭仅本次会话：刷新/重试/回前台不复活")
        XCTAssertEqual(calls.current, callsBefore, "关闭后不再请求该子行")

        // 新引擎（= App 重启，新会话）不再关闭：失败行重新可见（不持久化）
        let engine2 = DiscoverFeedEngine(loaders: [], primed: [:], subRowLoaders: [loader],
                                         now: { clock.now }, calendar: calendar)
        await engine2.loadIfNeeded()
        let snap2 = await engine2.snapshot()
        XCTAssertEqual(snap2.visibleSubRows.count, 1, "关闭不持久化 → 新会话重新显示失败行")
    }

    func testSubRowRetryRecoversFromFailure() async {
        let clock = DiscoverTestClock(day1)
        let calls = DiscoverTestBox<Int>(0)
        let loader = DiscoverSubRowLoader(id: .neteasePlaylists) { _ in
            calls.current += 1
            if calls.current == 1 { return .failure(.offline) }
            return .success(discoverTestNeteaseSquarePage(count: 2).items)
        }
        let engine = DiscoverFeedEngine(loaders: [], primed: [:], subRowLoaders: [loader],
                                        now: { clock.now }, calendar: calendar)
        await engine.loadIfNeeded()
        var snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display,
                       .failure(reason: FailureCopy.discoverNeteasePlaylistReason(.offline)))
        await engine.retrySubRow(.neteasePlaylists)
        snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display, .content(notice: nil), "重试成功恢复内容")
        XCTAssertEqual(calls.current, 2)
    }

    func testSubRowEmptyLoadedIsFailureRowAndDismissible() async {
        let clock = DiscoverTestClock(day1)
        let loader = DiscoverSubRowLoader(id: .neteasePlaylists) { _ in .success([]) }
        let engine = DiscoverFeedEngine(loaders: [], primed: [:], subRowLoaders: [loader],
                                        now: { clock.now }, calendar: calendar)
        await engine.loadIfNeeded()
        var snap = await engine.snapshot()
        XCTAssertEqual(snap.subRows.first?.display,
                       .failure(reason: FailureCopy.discoverNeteasePlaylistUnavailable),
                       "空数据 → 失败行（可重试/关闭）")
        XCTAssertEqual(snap.visibleSubRows.count, 1)

        // 空数据失败行同样可关闭（关闭按钮有效）
        await engine.dismissSubRow(.neteasePlaylists)
        snap = await engine.snapshot()
        XCTAssertTrue(snap.visibleSubRows.isEmpty, "空数据失败行可关闭")
        XCTAssertEqual(snap.subRows.first?.display, .hidden)
    }
}
