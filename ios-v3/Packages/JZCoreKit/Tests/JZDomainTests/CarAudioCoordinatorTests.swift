import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 假件

private actor CarFakePlayback: PlaybackControlling {
    private var state: PlaybackState
    private(set) var events: [PlaybackEvent] = []
    private(set) var snapshotCalls = 0

    init(state: PlaybackState = PlaybackState.idle()) { self.state = state }

    func setState(_ state: PlaybackState) { self.state = state }
    func snapshot() async -> PlaybackState {
        snapshotCalls += 1
        return state
    }
    func send(_ event: PlaybackEvent) async { events.append(event) }
    func updates() async -> AsyncStream<PlaybackState> { AsyncStream { _ in } }
}

private struct CarPlayAllCall: Equatable, Sendable {
    let tracks: [DisplayedTrack]
    let origin: QueueOrigin
}

private struct CarPlayCall: Equatable, Sendable {
    let visible: [DisplayedTrack]
    let tapped: TrackID
    let origin: QueueOrigin
}

private actor CarFakeStarter: QueueStarting {
    private(set) var playAllCalls: [CarPlayAllCall] = []
    private(set) var playCalls: [CarPlayCall] = []
    private(set) var shuffleCalls = 0

    func play(from visible: [DisplayedTrack], tapped: TrackID,
              origin: QueueOrigin) async -> Bool {
        playCalls.append(CarPlayCall(visible: visible, tapped: tapped, origin: origin))
        return true
    }

    func playAndStart(from visible: [DisplayedTrack], tapped: TrackID,
                      origin: QueueOrigin) async -> Bool {
        await play(from: visible, tapped: tapped, origin: origin)
    }

    func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        playAllCalls.append(CarPlayAllCall(tracks: visible, origin: origin))
    }

    func shuffleAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        shuffleCalls += 1
    }
}

private actor CarFakeSnapshots: PlaybackSnapshotStoring {
    private var snapshot: PlaybackSnapshot?
    private(set) var loadCalls = 0

    init(snapshot: PlaybackSnapshot? = nil) { self.snapshot = snapshot }
    func load() async -> PlaybackSnapshot? {
        loadCalls += 1
        return snapshot
    }
    func save(_ snapshot: PlaybackSnapshot) async { self.snapshot = snapshot }
    func clear() async { snapshot = nil }
}

private actor CarFakeCharts: CarChartSongsLoading {
    private(set) var calls: [Bool] = []
    private var result: Result<[DisplayedTrack], AppFailure>

    init(result: Result<[DisplayedTrack], AppFailure> = .success([])) { self.result = result }
    func set(_ result: Result<[DisplayedTrack], AppFailure>) { self.result = result }
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        calls.append(force)
        return result
    }
}

private actor GatedCarCharts: CarChartSongsLoading {
    private var continuation: CheckedContinuation<Result<[DisplayedTrack], AppFailure>, Never>?
    private(set) var calls = 0

    var isWaiting: Bool { continuation != nil }

    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        calls += 1
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func release(_ result: Result<[DisplayedTrack], AppFailure>) {
        continuation?.resume(returning: result)
        continuation = nil
    }
}

private actor CarFakeSettings: CarAutoPlayReading {
    private var enabled: Bool
    private(set) var calls = 0

    init(enabled: Bool) { self.enabled = enabled }
    func setEnabled(_ enabled: Bool) { self.enabled = enabled }
    func carAutoPlayEnabled() async -> Bool {
        calls += 1
        return enabled
    }
}

private final class CarFakeRoutes: CarRouteObserving, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: AsyncStream<AudioRoute>.Continuation?
    private var pending: [AudioRoute] = []
    private var subscriptionCount = 0

    var subscriptions: Int {
        lock.lock()
        defer { lock.unlock() }
        return subscriptionCount
    }

    func routes() -> AsyncStream<AudioRoute> {
        lock.lock()
        subscriptionCount += 1
        let (stream, continuation) = AsyncStream<AudioRoute>.makeStream()
        let buffered = pending
        pending.removeAll()
        self.continuation = continuation
        lock.unlock()
        for route in buffered { continuation.yield(route) }
        return stream
    }

    func emit(_ route: AudioRoute) {
        lock.lock()
        let current = continuation
        if current == nil { pending.append(route) }
        lock.unlock()
        current?.yield(route)
    }

    func finish() {
        lock.lock()
        continuation?.finish()
        continuation = nil
        lock.unlock()
    }
}

private final class CarRecordingDiagnostics: DiagnosticsPort, @unchecked Sendable {
    struct Entry: Equatable, Sendable {
        let event: String
        let level: DiagnosticLevel
    }

    private let lock = NSLock()
    private var storage: [Entry] = []

    var entries: [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var events: [String] { entries.map(\.event) }

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(Entry(event: event, level: level))
    }
}

// MARK: - 测试

final class CarAudioCoordinatorTests: XCTestCase {
    private struct Rig: Sendable {
        let coordinator: CarAudioCoordinator
        let playback: CarFakePlayback
        let starter: CarFakeStarter
        let snapshots: CarFakeSnapshots
        let charts: CarFakeCharts
        let settings: CarFakeSettings
        let routes: CarFakeRoutes
        let diagnostics: CarRecordingDiagnostics
    }

    private func carTrack(_ index: Int) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "car-\(index)"),
                       title: "车机歌\(index)", artists: ["歌手\(index)"],
                       album: "专辑\(index)", duration: 200, coverURL: nil, platform: .qq)
    }

    private func makeState(phase: PlaybackPhase, hasTrack: Bool) -> PlaybackState {
        var state = PlaybackState.idle()
        if hasTrack {
            state.queue = QueueFactory.all([carTrack(1)], origin: .search)
            state.index = 0
        }
        state.phase = phase
        return state
    }

    private func makeSnapshot(position: TimeInterval = 30, duration: TimeInterval = 200,
                              completedNaturally: Bool = false,
                              count: Int = 2) -> PlaybackSnapshot {
        PlaybackSnapshot(items: (0..<count).map { carTrack($0) }, origin: .search, index: 0,
                         position: position, duration: duration, mode: .repeatAll,
                         savedAt: Date(timeIntervalSince1970: 1_797_000_000),
                         completedNaturally: completedNaturally)
    }

    private func makeRig(state: PlaybackState = PlaybackState.idle(),
                         snapshot: PlaybackSnapshot? = nil,
                         chartResult: Result<[DisplayedTrack], AppFailure> = .success([]),
                         enabled: Bool = true) -> Rig {
        let playback = CarFakePlayback(state: state)
        let starter = CarFakeStarter()
        let snapshots = CarFakeSnapshots(snapshot: snapshot)
        let charts = CarFakeCharts(result: chartResult)
        let settings = CarFakeSettings(enabled: enabled)
        let routes = CarFakeRoutes()
        let diagnostics = CarRecordingDiagnostics()
        let coordinator = CarAudioCoordinator(playback: playback, starter: starter,
                                              snapshots: snapshots, charts: charts,
                                              settings: settings, routes: routes,
                                              diagnostics: diagnostics)
        return Rig(coordinator: coordinator, playback: playback, starter: starter,
                   snapshots: snapshots, charts: charts, settings: settings,
                   routes: routes, diagnostics: diagnostics)
    }

    private func waitFor(_ condition: @escaping @Sendable () async -> Bool,
                         attempts: Int = 200) async {
        for _ in 0..<attempts {
            if await condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    // MARK: - 触发 / 不触发

    func testPausedWithCurrentTrackSendsPlayCommand() async {
        let rig = makeRig(state: makeState(phase: .paused, hasTrack: true))

        await rig.coordinator.handle(route: .carAudio)

        let events = await rig.playback.events
        XCTAssertEqual(events, [.command(.play)], "暂停态已有当前曲 → 续播当前曲")
        let loads = await rig.snapshots.loadCalls
        XCTAssertEqual(loads, 0, "已有当前曲无需读断点快照")
        let chartCalls = await rig.charts.calls
        XCTAssertTrue(chartCalls.isEmpty, "有当前曲不取热门")
        let playAll = await rig.starter.playAllCalls
        XCTAssertTrue(playAll.isEmpty)
        let playCalls = await rig.starter.playCalls
        XCTAssertTrue(playCalls.isEmpty)
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:resume"])
        let levels = rig.diagnostics.entries.map(\.level)
        XCTAssertEqual(levels, [.info])
    }

    func testFailedWithCurrentTrackSendsPlayCommand() async {
        let rig = makeRig(state: makeState(phase: .failed(.offline), hasTrack: true))

        await rig.coordinator.handle(route: .carAudio)

        let events = await rig.playback.events
        XCTAssertEqual(events, [.command(.play)], "失败重试当前曲也走 command(.play)")
        let loads = await rig.snapshots.loadCalls
        XCTAssertEqual(loads, 0)
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:resume"])
    }

    func testBluetoothRouteTriggersPlayCurrent() async {
        let rig = makeRig(state: makeState(phase: .paused, hasTrack: true))

        await rig.coordinator.handle(route: .bluetooth)

        let events = await rig.playback.events
        XCTAssertEqual(events, [.command(.play)], "蓝牙与车机同属 isCarLike")
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:resume"])
    }

    func testNonCarRoutesAreIgnored() async {
        let routes: [AudioRoute] = [.builtInSpeaker, .usbAudio, .headphones, .airplay, .unknown]
        for route in routes {
            let rig = makeRig(state: makeState(phase: .paused, hasTrack: true))
            await rig.coordinator.handle(route: route)

            let events = await rig.playback.events
            XCTAssertTrue(events.isEmpty, "\(route.rawValue) 不触发自动播放")
            let chartCalls = await rig.charts.calls
            XCTAssertTrue(chartCalls.isEmpty, "\(route.rawValue) 不取热门")
            let playAll = await rig.starter.playAllCalls
            XCTAssertTrue(playAll.isEmpty)
            let loads = await rig.snapshots.loadCalls
            XCTAssertEqual(loads, 0, "\(route.rawValue) 不读断点快照")
            XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:ignored:not-car"],
                           "\(route.rawValue) 只记忽略诊断")
        }
    }

    func testDisabledSettingIgnoresCarRoute() async {
        let rig = makeRig(state: makeState(phase: .paused, hasTrack: true), enabled: false)

        await rig.coordinator.handle(route: .carAudio)

        let events = await rig.playback.events
        XCTAssertTrue(events.isEmpty)
        let chartCalls = await rig.charts.calls
        XCTAssertTrue(chartCalls.isEmpty)
        let loads = await rig.snapshots.loadCalls
        XCTAssertEqual(loads, 0)
        let settingCalls = await rig.settings.calls
        XCTAssertEqual(settingCalls, 1, "先读开关")
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:ignored:disabled"])
    }

    func testActivePhasesDoNotInterruptPlayback() async {
        for phase in [PlaybackPhase.playing, .resolving, .loading] {
            let rig = makeRig(state: makeState(phase: phase, hasTrack: phase == .playing),
                              snapshot: makeSnapshot())
            await rig.coordinator.handle(route: .carAudio)

            let events = await rig.playback.events
            XCTAssertTrue(events.isEmpty, "\(phase) 不动")
            let loads = await rig.snapshots.loadCalls
            XCTAssertEqual(loads, 0, "\(phase) 不读快照")
            let chartCalls = await rig.charts.calls
            XCTAssertTrue(chartCalls.isEmpty, "\(phase) 不取热门")
            let playAll = await rig.starter.playAllCalls
            XCTAssertTrue(playAll.isEmpty)
            XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:ignored:active"])
        }
    }

    // MARK: - 当前曲记忆（M8-S1 r2）

    func testRememberedSnapshotRestoresThenPlays() async {
        let snapshot = makeSnapshot(position: 30, duration: 200)
        let rig = makeRig(state: makeState(phase: .idle, hasTrack: false), snapshot: snapshot)

        await rig.coordinator.handle(route: .carAudio)

        let events = await rig.playback.events
        XCTAssertEqual(events, [.restore(snapshot), .command(.play)],
                       "有效记忆 → 先恢复为暂停态，再点播续上")
        let loads = await rig.snapshots.loadCalls
        XCTAssertEqual(loads, 1, "无当前曲才按需读快照")
        let chartCalls = await rig.charts.calls
        XCTAssertTrue(chartCalls.isEmpty, "有记忆不取热门")
        let playAll = await rig.starter.playAllCalls
        XCTAssertTrue(playAll.isEmpty)
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:restore"])
    }

    func testShortNearEndAndCompletedSnapshotsRestoreAndPlay() async {
        let hot = [carTrack(10), carTrack(11)]
        let cases: [(String, PlaybackSnapshot)] = [
            ("play-time<3s", makeSnapshot(position: 2, duration: 200)),
            ("remaining<8s", makeSnapshot(position: 195, duration: 200)),
            ("completedNaturally", makeSnapshot(position: 30, duration: 200,
                                                completedNaturally: true)),
            ("at-tail", makeSnapshot(position: 200, duration: 200)),
        ]
        for (name, snapshot) in cases {
            let rig = makeRig(state: makeState(phase: .idle, hasTrack: false),
                              snapshot: snapshot, chartResult: .success(hot))
            await rig.coordinator.handle(route: .carAudio)

            let events = await rig.playback.events
            XCTAssertEqual(events, [.restore(snapshot), .command(.play)],
                           "\(name)：任意进度记忆都恢复并续播，不回落热门")
            let loads = await rig.snapshots.loadCalls
            XCTAssertEqual(loads, 1, "\(name)：读过快照")
            let chartCalls = await rig.charts.calls
            XCTAssertTrue(chartCalls.isEmpty, "\(name)：不走热门")
            let playAll = await rig.starter.playAllCalls
            XCTAssertTrue(playAll.isEmpty, "\(name)：不播热门整列")
            let playCalls = await rig.starter.playCalls
            XCTAssertTrue(playCalls.isEmpty, "\(name)：不播单曲")
            XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:restore"], "\(name)")
        }
    }

    func testInvalidSnapshotFallsBackToHot() async {
        let hot = [carTrack(10), carTrack(11)]
        let rig = makeRig(state: makeState(phase: .idle, hasTrack: false),
                          snapshot: makeSnapshot(count: 0), chartResult: .success(hot))
        await rig.coordinator.handle(route: .carAudio)

        let events = await rig.playback.events
        XCTAssertTrue(events.isEmpty, "无有效记忆：不 restore、不直接发 playback 事件")
        let loads = await rig.snapshots.loadCalls
        XCTAssertEqual(loads, 1, "读过快照后判无记忆")
        let chartCalls = await rig.charts.calls
        XCTAssertEqual(chartCalls, [false], "热门兜底走 force:false")
        let playAll = await rig.starter.playAllCalls
        XCTAssertEqual(playAll, [CarPlayAllCall(tracks: hot, origin: .chart)],
                       "仅无历史时整列热门 origins=.chart")
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:hot"])
    }

    func testMissingSnapshotFallsBackToHot() async {
        let hot = [carTrack(12), carTrack(13)]
        let rig = makeRig(state: makeState(phase: .idle, hasTrack: false),
                          snapshot: nil, chartResult: .success(hot))

        await rig.coordinator.handle(route: .carAudio)

        let loads = await rig.snapshots.loadCalls
        XCTAssertEqual(loads, 1, "无当前曲要读快照确认没有可续项")
        let chartCalls = await rig.charts.calls
        XCTAssertEqual(chartCalls, [false])
        let playAll = await rig.starter.playAllCalls
        XCTAssertEqual(playAll, [CarPlayAllCall(tracks: hot, origin: .chart)])
        let events = await rig.playback.events
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(rig.diagnostics.events, ["car.autoplay:hot"])
    }

    // MARK: - 热门兜底失败/空

    func testHotEmptyOnlyRecordsDiagnosticAndDoesNotPlay() async {
        let rig = makeRig(state: makeState(phase: .idle, hasTrack: false),
                          snapshot: nil, chartResult: .success([]))

        await rig.coordinator.handle(route: .carAudio)

        let chartCalls = await rig.charts.calls
        XCTAssertEqual(chartCalls, [false])
        let playAll = await rig.starter.playAllCalls
        XCTAssertTrue(playAll.isEmpty, "热门空不播任何东西")
        let playCalls = await rig.starter.playCalls
        XCTAssertTrue(playCalls.isEmpty)
        let events = await rig.playback.events
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(rig.diagnostics.entries, [
            CarRecordingDiagnostics.Entry(event: "car.autoplay:hot-failed:empty", level: .warning)
        ])
    }

    func testHotFailureOnlyRecordsDiagnosticAndDoesNotPlay() async {
        let rig = makeRig(state: makeState(phase: .idle, hasTrack: false),
                          snapshot: nil, chartResult: .failure(.offline))

        await rig.coordinator.handle(route: .carAudio)

        let chartCalls = await rig.charts.calls
        XCTAssertEqual(chartCalls, [false])
        let playAll = await rig.starter.playAllCalls
        XCTAssertTrue(playAll.isEmpty, "热门失败不播任何东西")
        let playCalls = await rig.starter.playCalls
        XCTAssertTrue(playCalls.isEmpty, "绝不退回单曲")
        let events = await rig.playback.events
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(rig.diagnostics.entries, [
            CarRecordingDiagnostics.Entry(event: "car.autoplay:hot-failed:offline",
                                          level: .warning)
        ])
    }

    // MARK: - 监听 / 开关 / 重入

    func testStartSubscribesOnceAndHandlesRouteEvents() async {
        let rig = makeRig(state: makeState(phase: .paused, hasTrack: true))
        let routes = rig.routes
        let playback = rig.playback
        let diagnostics = rig.diagnostics

        await rig.coordinator.start()
        await rig.coordinator.start()
        await waitFor { routes.subscriptions == 1 }
        let subscriptions = routes.subscriptions
        XCTAssertEqual(subscriptions, 1, "start 幂等：只订阅一次 routes")

        routes.emit(.carAudio)
        await waitFor { await playback.events == [.command(.play)] }
        let events = await playback.events
        XCTAssertEqual(events, [.command(.play)])

        routes.emit(.usbAudio)
        await waitFor { diagnostics.events.count == 2 }
        XCTAssertEqual(diagnostics.events,
                       ["car.autoplay:resume", "car.autoplay:ignored:not-car"])
        routes.finish()
    }

    func testSettingToggleTakesEffectOnNextRoute() async {
        let rig = makeRig(state: makeState(phase: .paused, hasTrack: true), enabled: false)

        await rig.coordinator.handle(route: .carAudio)
        let firstEvents = await rig.playback.events
        XCTAssertTrue(firstEvents.isEmpty, "开关关：不触发")

        await rig.settings.setEnabled(true)
        await rig.coordinator.handle(route: .carAudio)

        let events = await rig.playback.events
        XCTAssertEqual(events, [.command(.play)], "开关改完下一次触发即生效")
        XCTAssertEqual(rig.diagnostics.events,
                       ["car.autoplay:ignored:disabled", "car.autoplay:resume"])
    }

    func testReentrantRouteIsIgnoredWhileHandling() async {
        let gated = GatedCarCharts()
        let playback = CarFakePlayback(state: makeState(phase: .idle, hasTrack: false))
        let starter = CarFakeStarter()
        let snapshots = CarFakeSnapshots(snapshot: nil)
        let settings = CarFakeSettings(enabled: true)
        let routes = CarFakeRoutes()
        let diagnostics = CarRecordingDiagnostics()
        let coordinator = CarAudioCoordinator(playback: playback, starter: starter,
                                              snapshots: snapshots, charts: gated,
                                              settings: settings, routes: routes,
                                              diagnostics: diagnostics)
        let hot = [carTrack(20), carTrack(21)]

        let first = Task { await coordinator.handle(route: .carAudio) }
        await waitFor { await gated.isWaiting }
        await coordinator.handle(route: .carAudio)

        let callsWhileHandling = await gated.calls
        XCTAssertEqual(callsWhileHandling, 1, "处理中再来的路由事件不重复取热门")
        let busyDiagnostics = diagnostics.events
        XCTAssertEqual(busyDiagnostics, ["car.autoplay:ignored:busy"])

        await gated.release(.success(hot))
        await first.value
        let playAll = await starter.playAllCalls
        XCTAssertEqual(playAll, [CarPlayAllCall(tracks: hot, origin: .chart)])
        XCTAssertEqual(diagnostics.events,
                       ["car.autoplay:ignored:busy", "car.autoplay:hot"])
    }

    // MARK: - SettingsStore 适配

    func testSettingsStoreAdapterReadsCarAutoPlayKey() async {
        let settings = SettingsStore(files: MemoryDownloadFileStore())

        let initial = await settings.carAutoPlayEnabled()
        XCTAssertTrue(initial, "默认开启（SettingsPolicies 默认值）")

        settings.set(.carAutoPlay, .bool(false))
        let disabled = await settings.carAutoPlayEnabled()
        XCTAssertFalse(disabled, "关开关后立即读到 false")

        settings.set(.carAutoPlay, .bool(true))
        let enabled = await settings.carAutoPlayEnabled()
        XCTAssertTrue(enabled)
    }
}
