import Foundation
import Observation
import JZCore
import JZDomain

/// 识曲页唯一视图状态模型（FR-REC-001/002/006/008/010/011；M7-S1）。
///
/// 只做四件事：订阅引擎状态/电平/设置、把按钮动作转给引擎与唯一队列入口、
/// 把状态映射成 `RecognizeCopy`/`FailureCopy` 文案、收到结果后重读历史。
/// 结果卡/其它版本/历史/队列的数据全部来自 `RecognizeResult` / `history`：
/// 本模型不重算身份、不重搜、不造队列、不另存第二份文案或历史（G24 R2/R4）。
@MainActor
@Observable
public final class RecognizeModel {
    /// 状态机镜像（由 `engine.updates()` 驱动；初值 idle，页面首帧不等权限/网络）。
    public private(set) var state: RecognizeState = .idle
    /// 已平滑的采集电平（0…1；系数在 `RecognizePolicies` / `RecognizeMotion`）。
    public private(set) var level: Float = 0
    /// 最近识过（引擎经 `LibraryStore` 读出，最新在前、≤50）。
    public private(set) var history: [DisplayedTrack] = []
    /// 设置变更计数：`recognizeSeconds` 读取设置时依赖它触发重算（与设置页同源，FR-SET-005）。
    public private(set) var revision = 0

    private let engine: any RecognizeControlling
    private let starter: any QueueStarting
    private let settings: SettingsStore
    private let settingsOpener: any SystemSettingsOpening

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var levelsTask: Task<Void, Never>?
    @ObservationIgnored private var settingsTask: Task<Void, Never>?
    @ObservationIgnored private var observing = false

    public init(engine: any RecognizeControlling,
                starter: any QueueStarting,
                settings: SettingsStore,
                settingsOpener: any SystemSettingsOpening) {
        self.engine = engine
        self.starter = starter
        self.settings = settings
        self.settingsOpener = settingsOpener
    }

    // MARK: - 设置（与设置页同一个 SettingsStore；改完下一次开始生效）

    public var recognizeSeconds: Int {
        _ = revision
        return RecognizePolicies.normalizedSeconds(settings.int(.recognizeSeconds))
    }

    public func setRecognizeSeconds(_ seconds: Int) {
        // 聆听/辨认中不可改时长（FR-REC-001 / FR-SET-005）：菜单已 `.disabled`，模型侧再守住状态不变量
        // （即使系统放行点击，也不接受中途改时长；下一次开始才生效）。
        guard !isBusy else { return }
        settings.set(.recognizeSeconds, .int(RecognizePolicies.normalizedSeconds(seconds)))
        revision += 1
    }

    // MARK: - 订阅（幂等；`.task` 里调用；页面首帧不触发权限/网络/WebKit）

    public func startObserving() async {
        if !observing {
            observing = true
            let updates = await engine.updates()
            updatesTask = Task { [weak self] in
                for await next in updates {
                    guard let self else { return }
                    self.apply(next)
                }
            }
            let changes = settings.changes()
            settingsTask = Task { [weak self] in
                for await change in changes {
                    guard let self, change.key == .recognizeSeconds else { continue }
                    self.revision += 1
                }
            }
        }
        await loadHistory()
    }

    public func loadHistory() async {
        history = await engine.history()
    }

    // MARK: - 自动开始（K5：Intent「听歌识曲」只投请求，由识曲页消费）

    /// 自动开录请求序号：`requestAutoStart()` 只加计数（可在识曲页出现之前调用）；
    /// 由 `consumeAutoStartIfNeeded()` 在页面 `startObserving()` 之后消费，页面首帧不会自动开始。
    public private(set) var autoStartRequest = 0
    @ObservationIgnored private var consumedAutoStart = 0

    /// 请求自动开始一轮聆听（busy 时由消费端忽略；非 busy 开新一轮）。
    public func requestAutoStart() {
        autoStartRequest += 1
    }

    /// 消费一次自动开录请求：同一序号只消费一次；聆听/辨认中忽略（不打断当前一轮）。
    public func consumeAutoStartIfNeeded() async {
        guard autoStartRequest != consumedAutoStart else { return }
        consumedAutoStart = autoStartRequest
        guard !isBusy else { return }
        await start()
    }

    // MARK: - 单按钮动作（FR-REC-001/002）

    /// 开始一轮：读当前设置时长 → 重新订阅电平流 → 由引擎跑完整轮（终态才返回）。
    public func start() async {
        let seconds = recognizeSeconds
        await subscribeLevels()
        await engine.start(seconds: seconds)
    }

    /// 再点一下取消（listening/resolving/result 任意时刻；幂等回 idle，不写历史）。
    public func cancel() async {
        levelsTask?.cancel()
        await engine.cancel()
    }

    /// 离开识曲 Tab / 打开播放页：只取消进行中的聆听/辨认（FR-REC-002）；已出的结果/没听出来/失败保留，
    /// 不会因为切走或开播放页把结果清掉（`result` 态打开播放页时为空操作）。
    public func leave() async {
        guard isBusy else { return }
        levelsTask?.cancel()
        await engine.cancel()
    }

    /// 无麦克风权限时的「去设置」入口（经 `SystemSettingsOpening` 端口，视图层不碰 UIKit/URL）。
    public func openSettings() async {
        await settingsOpener.openAppSettings()
    }

    // MARK: - 起播（队列口径唯一：点主结果=主+其它版本；点其它版本行=其它版本整列；点历史行=历史整列）

    /// 返回值 = 是否真的起播（P6：起播成功才自动打开播放页；失败/无队列不打开）。
    @discardableResult
    public func playMain() async -> Bool {
        guard case .result(let result) = state, let main = result.main else { return false }
        let tracks = [main] + result.others.map(\.track)
        return await starter.play(from: tracks, tapped: main.id, origin: .recognize)
    }

    @discardableResult
    public func playOther(_ id: TrackID) async -> Bool {
        guard case .result(let result) = state else { return false }
        return await starter.play(from: result.others.map(\.track), tapped: id, origin: .recognize)
    }

    @discardableResult
    public func playHistory(_ id: TrackID) async -> Bool {
        await starter.play(from: history, tapped: id, origin: .recognize)
    }

    // MARK: - 展示映射（文案全部来自 JZCore；Features 不写错误类字面量）

    public var result: RecognizeResult? {
        if case .result(let result) = state { return result }
        return nil
    }

    /// 听中/辨认中：时长菜单禁用、阶段按钮语义为「取消」。
    public var isBusy: Bool {
        switch state {
        case .listening, .resolving: return true
        case .idle, .result, .noMatch, .failed: return false
        }
    }

    public var remainingSeconds: Int? {
        if case .listening(let remaining, _) = state { return remaining }
        return nil
    }

    public var totalSeconds: Int {
        if case .listening(_, let total) = state { return total }
        return recognizeSeconds
    }

    public var statusTitle: String {
        switch state {
        case .idle: return RecognizeCopy.idleTitle
        case .listening: return RecognizeCopy.listeningTitle
        case .resolving: return RecognizeCopy.resolvingTitle
        case .result: return RecognizeCopy.resultTitle
        case .noMatch: return FailureCopy.recognizeNoMatchTitle
        case .failed: return failedTitle ?? FailureCopy.recognizeChannelFailedTitle
        }
    }

    public var statusDetail: String {
        switch state {
        case .idle: return RecognizeCopy.idleDetail
        case .listening(let remaining, _): return RecognizeCopy.listeningDetail(remaining: remaining)
        case .resolving: return RecognizeCopy.resolvingDetail
        case .result: return ""
        case .noMatch: return FailureCopy.recognizeNoMatchDetail
        case .failed: return failedDetail ?? ""
        }
    }

    /// 失败态标题（`.failed` 才有值；`.noMatch` 是独立态，不是失败）。
    public var failedTitle: String? {
        guard case .failed(let failure) = state else { return nil }
        switch failure {
        case .permissionDenied: return FailureCopy.recognizeNoPermissionTitle
        case .captureUnavailable: return FailureCopy.recognizeNoCaptureTitle
        case .tooQuiet: return FailureCopy.recognizeTooQuietTitle
        case .channelFailed: return FailureCopy.recognizeChannelFailedTitle
        }
    }

    /// 失败态说明（通道失败带可看原因；原因由引擎按 `FailureCopy.recognizeChannelFailure` 拼好）。
    public var failedDetail: String? {
        guard case .failed(let failure) = state else { return nil }
        switch failure {
        case .permissionDenied: return FailureCopy.recognizeNoPermissionDetail
        case .captureUnavailable: return FailureCopy.recognizeNoCaptureDetail
        case .tooQuiet: return FailureCopy.recognizeTooQuietDetail
        case .channelFailed(let reason): return FailureCopy.recognizeChannelFailedDetail(reason)
        }
    }

    /// 重试按钮标题：noMatch=再听一次；failed=再试一次；其它态 nil。
    public var retryButtonTitle: String? {
        switch state {
        case .noMatch: return FailureCopy.recognizeRetryListen
        case .failed: return FailureCopy.recognizeRetryAgain
        case .idle, .listening, .resolving, .result: return nil
        }
    }

    /// 无权限失败：额外显示「去设置」（`FailureCopy.recognizeOpenSettings`）。
    public var showsOpenSettings: Bool {
        if case .failed(.permissionDenied) = state { return true }
        return false
    }

    // MARK: - 内部：状态/电平/历史

    private func apply(_ next: RecognizeState) {
        state = next
        if case .listening = next {
            // 保持电平平滑；离开 listening 时归零（失败/结果/取消后舞台不残留电平）。
        } else {
            level = 0
        }
        if case .result = next {
            refreshHistory()
        }
    }

    /// 结果态刷新历史（引擎已先写 `LibraryStore`，再 emit result；这里只重读，不自己写）。
    private func refreshHistory() {
        Task { [weak self] in
            guard let self else { return }
            let items = await self.engine.history()
            self.history = items
        }
    }

    /// 每次 `start()` 重新订阅：capture 的 levels 流在 stop/cancel 后结束（引擎只转发、不缓存）。
    private func subscribeLevels() async {
        levelsTask?.cancel()
        let levels = await engine.levels()
        levelsTask = Task { [weak self] in
            for await raw in levels {
                guard let self else { return }
                guard case .listening = self.state else { continue }
                let smoothed = RecognizeMotion.smoothedLevel(previous: Double(self.level),
                                                             rms: Double(raw))
                self.level = Float(RecognizeMotion.clamp01(smoothed))
            }
        }
    }
}
