import Foundation
import Observation
import JZCore
import JZDomain

/// 识曲页唯一视图状态模型（FR-REC-001/002/006/008/010/011；M7-S1；T107 后台实时活动；T109 手动重试）。
///
/// 只做四件事：订阅引擎状态/电平/设置、把按钮动作转给引擎与唯一队列入口、
/// 把状态映射成 `RecognizeCopy`/`FailureCopy` 文案、收到结果后重读历史。
/// 结果卡/其它版本/历史/队列的数据全部来自 `RecognizeResult` / `history`：
/// 本模型不重算身份、不重搜、不造队列、不另存第二份文案或历史（G24 R2/R4）。
/// T107：App 内不显示小卡，只有 App 非 active 时把 `RecognizeActivityState` 经
/// `RecognizeActivityPolicy` 发成系统实时活动（port 由 App 适配器实现）。
/// T109：一次开始只跑一轮；`.noMatch`/failed 停在当前态，不自动续轮；识曲页和小卡都必须手动重试。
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
    /// 本轮识别进行中（启动间隙到本轮终态；result/noMatch/failed/idle 即结束）。
    public private(set) var isSessionActive = false

    private let engine: any RecognizeControlling
    private let starter: any QueueStarting
    private let settings: SettingsStore
    private let settingsOpener: any SystemSettingsOpening
    fileprivate let activity: (any RecognitionActivityPublishing)?
    /// 收藏页唯一状态源（T110：结果卡心形 / 小卡「收藏/已收藏」）；只读状态，写经 `FavoriteModel`。
    private let favoriteModel: FavoriteModel?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var levelsTask: Task<Void, Never>?
    @ObservationIgnored private var settingsTask: Task<Void, Never>?
    @ObservationIgnored private var observing = false
    /// App 是否在前台（active）；默认 true（启动即前台）。只有 false 才发布系统小卡。
    @ObservationIgnored fileprivate var appActive = true
    @ObservationIgnored fileprivate var lastPublishedActivity: RecognizeActivitySnapshot?
    @ObservationIgnored fileprivate var hasPublishedActivity = false
    @ObservationIgnored fileprivate var activityPublishing = false
    @ObservationIgnored fileprivate var activityPublishRequested = false
    /// 会话启动间隙点取消的意图（`start()` 在调用引擎前先检查，避免「取消后仍开录」）。
    @ObservationIgnored private var sessionCancelRequested = false
    /// 后台重试 Intent 的「等开始」等待者：第一次状态变化（listening/resolving/终态）或 `start()` 返回时唤醒。
    @ObservationIgnored private var startWaiters: [CheckedContinuation<Void, Never>] = []
    /// T112：本轮 listening 的固定结束时间（epoch 秒）——整轮不变，供小卡原生走秒；
    /// 模型只在阶段变化时 update 活动（不再每秒 update，避免灵动岛闪）。
    @ObservationIgnored private var listeningEndsAt: Double?
    /// 会话序号：取消后立刻重新开始，上一轮 `start()` 收尾不得清掉新会话的 `isSessionActive`。
    @ObservationIgnored private var sessionToken: UInt64 = 0
    /// T131：失败/没听出后的 45 秒后台重试窗口是否打开（引擎推送）——窗口开着才发布 noMatch/failed 灵动岛，
    /// 到期/释放后（false）收起灵动岛。
    @ObservationIgnored private var retryWindowOpen = false
    @ObservationIgnored private var retryWindowTask: Task<Void, Never>?

    public init(engine: any RecognizeControlling,
                starter: any QueueStarting,
                settings: SettingsStore,
                settingsOpener: any SystemSettingsOpening,
                activity: (any RecognitionActivityPublishing)? = nil,
                favorites: FavoriteModel? = nil) {
        self.engine = engine
        self.starter = starter
        self.settings = settings
        self.settingsOpener = settingsOpener
        self.activity = activity
        self.favoriteModel = favorites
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

    // MARK: - T110：后台识别小卡开关（映射华为识曲页「悬浮窗/后台识别」）

    public var backgroundRecognitionEnabled: Bool {
        _ = revision
        return settings.bool(.recognizeBackground)
    }

    /// 关掉时：如果当前不在前台，立刻停止本轮；回到 App 也不自动续轮（T109）。
    /// T131：同时关掉后台重试窗口并释放保活会话（引擎侧唯一判定）。
    public func setBackgroundRecognitionEnabled(_ enabled: Bool) {
        settings.set(.recognizeBackground, .bool(enabled))
        revision += 1
        if !enabled, !appActive, isBusy {
            Task { [weak self] in await self?.cancel() }
        }
        syncBackgroundRetryAllowed()
        requestActivityPublish()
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

    // MARK: - 单按钮动作（FR-REC-001/002；T107 持续识别）

    /// 开始一轮识别（T109）：读当前设置时长 → 重新订阅电平流 → 由引擎只跑一轮
    /// （12/15/20 秒）；`.noMatch`/failed 停在当前态，不自动续轮。再手动点重试会重新调用这里。
    public func start() async {
        guard !isSessionActive else { return }
        let seconds = recognizeSeconds
        sessionCancelRequested = false
        sessionToken &+= 1
        let token = sessionToken
        isSessionActive = true
        requestActivityPublish()
        await subscribeLevels()
        guard !sessionCancelRequested, token == sessionToken else {
            if token == sessionToken {
                isSessionActive = false
                requestActivityPublish()
            }
            return
        }
        await engine.start(seconds: seconds)
        guard token == sessionToken else { return }
        isSessionActive = false
        requestActivityPublish()
        resumeStartWaiters()
    }

    /// 系统小卡「重试 / 继续识别」按钮的唯一入口（T109）：App 可在后台；不改 Tab/不切页面。
    /// 只在当前没有进行中的那一轮时开新一轮；识曲页的「再听一次/再试一次」走同一个 `start()`。
    /// **等这一轮真正开始（或到终态）才返回**：后台 Intent 要在这段时间里保持执行，
    /// 否则系统在 perform 返回后挂起 App，音频会话来不及激活（真机 r63：起一轮后挂到回前台才继续）。
    /// 只等启动阶段，不等整轮结束（取消仍能及时被消费）。
    public func retryFromSystemAwaitingStart() async {
        guard !isBusy else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            startWaiters.append(continuation)
            Task { [weak self] in await self?.start() }
        }
    }

    /// 再点一下取消（本轮 listening/resolving/启动间隙任意时刻；幂等回 idle，不写历史）。
    public func cancel() async {
        sessionCancelRequested = true
        levelsTask?.cancel()
        await engine.cancel()
        resumeStartWaiters()
    }

    /// 保留给旧调用（RootShellView 已不再在切 Tab/开播放页时调用）：只取消进行中的识别；
    /// 已出的结果/没听出来/失败保留（`result` 态为空操作）。T107 起离开 Tab/开播放页不停止识别。
    public func leave() async {
        guard isBusy else { return }
        sessionCancelRequested = true
        levelsTask?.cancel()
        await engine.cancel()
    }

    /// App 生命周期（RootShellView 的 scenePhase 回调）：只有 App 非 active 才发布系统小卡；
    /// active=true 发布 nil（结束活动；回到 App 小卡消失），false 按当前状态发布快照。
    /// T110：关闭后台识别开关时，离开 App 就停止本轮，不显示小卡、不在后台继续听。
    public func setAppActive(_ active: Bool) {
        appActive = active
        if !active, !backgroundRecognitionEnabled, isBusy {
            Task { [weak self] in await self?.cancel() }
        }
        syncBackgroundRetryAllowed()
        requestActivityPublish()
    }

    // MARK: - T110：结果收藏（与收藏页同一 FavoriteModel；结果卡心形/小卡收藏按钮）

    public var isResultFavorite: Bool {
        guard let main = result?.main, let favoriteModel else { return false }
        return favoriteModel.isFavorite(main)
    }

    public func toggleResultFavorite() async {
        guard let main = result?.main, let favoriteModel else { return }
        await favoriteModel.start()
        await favoriteModel.toggle(main)
        requestActivityPublish()
    }

    /// 无麦克风权限时的「去设置」入口（经 `SystemSettingsOpening` 端口，视图层不碰 UIKit/URL）。
    public func openSettings() async {
        await settingsOpener.openAppSettings()
    }

    // MARK: - 起播（队列口径唯一：点主结果=主+其它版本；点其它版本行=其它版本整列；点历史行=历史整列）

    /// 返回值 = 是否真的起播（P6：起播成功才自动打开播放页；失败/无队列不打开）。
    @discardableResult
    /// T117：结果卡/灵动岛的「播放」是显式播放动作——同曲暂停时要恢复播放（不能只开播放页）。
    public func playMain() async -> Bool {
        guard case .result(let result) = state, let main = result.main else { return false }
        let tracks = [main] + result.others.map(\.track)
        return await starter.playAndStart(from: tracks, tapped: main.id, origin: .recognize)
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

    /// 本轮进行中（启动间隙 / listening / resolving）：时长菜单禁用、按钮语义为「取消」。
    public var isBusy: Bool {
        if isSessionActive { return true }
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
        case .noMatch:
            return FailureCopy.recognizeNoMatchTitle
        case .failed: return failedTitle ?? FailureCopy.recognizeChannelFailedTitle
        }
    }

    public var statusDetail: String {
        switch state {
        case .idle: return RecognizeCopy.idleDetail
        case .listening(let remaining, _): return RecognizeCopy.listeningDetail(remaining: remaining)
        case .resolving: return RecognizeCopy.resolvingDetail
        case .result: return ""
        case .noMatch:
            return FailureCopy.recognizeNoMatchDetail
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

    /// 重试按钮标题：noMatch=再听一次；failed=再试一次；其它态 nil（T109 全部手动重试）。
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
        if case .listening(let remaining, _) = next {
            // T112：进入本轮 listening 时定一次结束时间，之后每秒的 remaining 变化不再改它。
            if listeningEndsAt == nil {
                listeningEndsAt = Date().timeIntervalSince1970 + Double(max(0, remaining))
            }
        } else {
            // 保持电平平滑；离开 listening 时归零（失败/结果/取消后舞台不残留电平）。
            level = 0
            listeningEndsAt = nil
        }
        switch next {
        case .result:
            isSessionActive = false
            refreshHistory()
        case .noMatch, .failed, .idle:
            // T109：noMatch/failed 是本轮终态（不自动续轮），本轮会话结束，重试必须手动。
            isSessionActive = false
        case .listening, .resolving:
            break
        }
        requestActivityPublish()
        // 后台重试 Intent 等的是「这一轮真的开始/有了终态」：第一次状态变化即放行（只等启动阶段）。
        resumeStartWaiters()
    }

    /// 放行所有等「新一轮开始」的后台重试 Intent（幂等；无等待者时为空操作）。
    private func resumeStartWaiters() {
        guard !startWaiters.isEmpty else { return }
        let waiters = startWaiters
        startWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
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

extension RecognizeModel {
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
            // T131：失败/没听出后的 45 秒后台重试窗口（到期/释放后收起灵动岛）。
            let windows = await engine.retryWindowUpdates()
            retryWindowTask = Task { [weak self] in
                for await open in windows {
                    guard let self else { return }
                    self.retryWindowOpen = open
                    self.requestActivityPublish()
                }
            }
            let changes = settings.changes()
            settingsTask = Task { [weak self] in
                for await change in changes {
                    guard let self else { continue }
                    if change.key == .recognizeSeconds || change.key == .recognizeBackground {
                        self.revision += 1
                    }
                }
            }
        }
        syncBackgroundRetryAllowed()
        await loadHistory()
    }

    public func loadHistory() async {
        history = await engine.history()
    }

    /// T131：把「App 非前台 + 开启后台识别」同步给引擎（允许/禁止失败后保活 45 秒重试窗口）。
    /// 回 App / 关后台识别时关闭窗口并释放保活会话（规则在引擎侧，模型只接线）。
    fileprivate func syncBackgroundRetryAllowed() {
        let allowed = !appActive && backgroundRecognitionEnabled
        Task { [weak self] in
            guard let self else { return }
            await self.engine.setBackgroundRetryAllowed(allowed)
        }
    }
}

extension RecognizeModel {
    // MARK: - 系统实时活动（T107；唯一状态源 → RecognizeActivityState → Policy）

    /// `RecognizeState` + `isSessionActive` → JZCore 纯输入（不在这里写小卡文案/不造第二份识别状态）。
    fileprivate var activityState: RecognizeActivityState {
        switch state {
        case .idle: return .idle
        case .listening(let remaining, let total):
            return .listening(remainingSeconds: remaining, totalSeconds: total)
        case .resolving: return .resolving
        case .result(let result): return .result(result)
        case .noMatch: return .noMatch
        case .failed:
            return .failed(title: failedTitle ?? FailureCopy.recognizeChannelFailedTitle,
                           detail: failedDetail ?? "")
        }
    }

    /// 请求发布一次系统小卡（串行泵：只保留最新状态；只在 App 非 active 时真正发快照）。
    fileprivate func requestActivityPublish() {
        guard activity != nil else { return }
        activityPublishRequested = true
        guard !activityPublishing else { return }
        activityPublishing = true
        Task { [weak self] in
            guard let self else { return }
            await self.drainActivityPublishes()
        }
    }

    fileprivate func drainActivityPublishes() async {
        while activityPublishRequested {
            activityPublishRequested = false
            await publishCurrentActivity()
        }
        activityPublishing = false
    }

    fileprivate func publishCurrentActivity() async {
        guard let activity else { return }
        let snapshot = backgroundRecognitionEnabled
            ? RecognizeActivityPolicy.snapshot(for: activityState,
                                               appActive: appActive,
                                               isFavorite: isResultFavorite,
                                               listeningEndsAt: listeningEndsAt,
                                               retryWindowOpen: retryWindowOpen)
            : nil
        guard shouldPublishActivity(snapshot) else { return }
        hasPublishedActivity = true
        lastPublishedActivity = snapshot
        await activity.publish(snapshot)
    }

    /// T112：只在内容真的变了才 `Activity.update`——listening 的每秒剩余秒数不算变化
    /// （倒计时由 Widget 原生走秒）；阶段/歌名/收藏/失败说明变化才算。
    fileprivate func shouldPublishActivity(_ snapshot: RecognizeActivitySnapshot?) -> Bool {
        guard hasPublishedActivity else { return true }
        switch (snapshot, lastPublishedActivity) {
        case (nil, nil):
            return false
        case let (next?, previous?):
            return !RecognizeActivityPolicy.hasSamePublishedContent(next, previous)
        default:
            return true
        }
    }
}
