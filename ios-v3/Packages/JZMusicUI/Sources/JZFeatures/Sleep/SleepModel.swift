import Foundation
import Observation
import JZCore
import JZDomain

/// 助眠页唯一视图状态模型（FR-SLEEP-001~008；M7-S3）。
///
/// 只做两件事：持有引擎 `SleepSnapshot`（订阅 `updates()`）、把页面动作转发成 `SleepServing` 命令。
/// 混音层/音量/定时/下载/自定义组合的唯一真值都在引擎；本模型不缓存第二份、不自己判定起播或保留、
/// 不构造目录/组合/端口，也不碰文件/网络/计时器（G02/G26）。
@MainActor
@Observable
public final class SleepModel {
    /// 引擎快照（初始为空快照；`start()` 后由 `serving.snapshot()` 与 `updates()` 驱动）。
    public private(set) var snapshot: SleepSnapshot
    /// 当前分类胶囊（纯展示态，不写引擎；默认自然）。
    public var selectedCategory: SleepCategoryID = .nature

    private let serving: any SleepServing
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var started = false

    public init(serving: any SleepServing) {
        self.serving = serving
        self.snapshot = Self.emptySnapshot
    }

    // MARK: - 生命周期（页面 `.task` 懒启动；App 启动不碰助眠 I/O）

    /// 首次出现时订阅快照并懒启动引擎（幂等；再次进入不重启、不丢混音/定时）。
    /// 每次进页（含重进）都在拿到快照后后台预热当前分类 + 6 套内置组合层；不阻塞首帧。
    public func start() async {
        if !started {
            started = true
            let updates = await serving.updates()
            updatesTask = Task { [weak self] in
                for await next in updates {
                    guard let self else { return }
                    self.snapshot = next
                }
            }
            await serving.start()
            snapshot = await serving.snapshot()
        }
        let category = selectedCategory
        let serving = self.serving
        Task {
            await serving.prefetch(category: category)
        }
        // T80：进助眠页也按 TTL 刷新精选钢琴歌单（不占 owner、不播；TTL 内零请求）。
        Task {
            await serving.prefetch(category: .piano)
        }
    }

    /// 切分类：只改展示态并后台预热该分类（不写引擎层/音量；引擎不因预热改 phase/owner）。
    public func selectCategory(_ id: SleepCategoryID) {
        selectedCategory = id
        let serving = self.serving
        Task {
            await serving.prefetch(category: id)
        }
    }

    /// 回前台后校准定时/淡出（引擎按绝对时间处理，不存第二份剩余秒数）。
    public func reconcile() async {
        await serving.reconcile()
    }

    // MARK: - 命令（只转发给引擎）

    public func toggleLayer(_ id: SleepSoundID) async { await serving.toggleLayer(id) }
    public func setLevel(_ id: SleepSoundID, _ volume: Float) async { await serving.setLevel(id, volume) }
    public func applyPreset(_ id: SleepPresetID) async { await serving.applyPreset(id) }

    @discardableResult
    public func savePreset(name: String) async -> SleepPresetID? {
        await serving.savePreset(name: name)
    }

    public func deletePreset(_ id: SleepPresetID) async { await serving.deletePreset(id) }
    public func resetMix() async { await serving.resetMix() }
    public func play() async { await serving.play() }
    public func pause() async { await serving.pause() }
    public func setTimer(minutes: Int?) async { await serving.setTimer(minutes: minutes) }
    public func download(_ id: SleepSoundID) async { await serving.download(id) }
    public func downloadCategory(_ category: SleepCategoryID) async { await serving.downloadCategory(category) }
    public func removeDownload(_ id: SleepSoundID) async { await serving.removeDownload(id) }
    public func removeAllDownloads() async { await serving.removeAllDownloads() }
    public func clearCache() async { await serving.clearCache() }
    public func dismissNotice() async { await serving.dismissNotice() }

    // MARK: - T80 助眠钢琴（只转发命令；展示读 snapshot.piano）

    public func togglePiano() async { await serving.togglePiano() }
    public func setPianoLevel(_ volume: Float) async { await serving.setPianoLevel(volume) }
    public func pianoSkip() async { await serving.pianoSkip() }
    public func pianoNextBatch() async { await serving.pianoNextBatch() }
    public func setPianoMode(_ mode: SleepPianoMode) async { await serving.setPianoMode(mode) }

    // MARK: - 展示投影（只读快照；文案全部来自 SleepCopy / FailureCopy）

    public var selectedCategoryName: String {
        snapshot.categories.first { $0.id == selectedCategory }?.name ?? ""
    }

    public var soundsInSelectedCategory: [SleepSound] {
        snapshot.sounds.filter { $0.category == selectedCategory }
    }

    public func sound(_ id: SleepSoundID) -> SleepSound? {
        snapshot.sounds.first { $0.id == id }
    }

    public func isOn(_ id: SleepSoundID) -> Bool { snapshot.isOn(id) }

    public func isPreparing(_ id: SleepSoundID) -> Bool {
        snapshot.layers.first { $0.id == id }?.phase == .preparing
    }

    public func level(_ id: SleepSoundID) -> Float { snapshot.level(for: id) }

    public func isDownloaded(_ id: SleepSoundID) -> Bool {
        snapshot.assets.downloaded.contains(id)
    }

    public func isDownloading(_ id: SleepSoundID) -> Bool {
        snapshot.assets.downloading.contains(id)
    }

    // MARK: - T80 助眠钢琴投影

    public var piano: SleepPianoState { snapshot.piano }
    public var pianoIsOn: Bool { snapshot.piano.isActive }
    public var pianoIsPreparing: Bool { snapshot.piano.phase == .preparing }
    public var pianoLevel: Float { snapshot.piano.level }

    /// 混音条层数：白噪音层 + 打开的钢琴层（同一套等响度/淡出/定时）。
    public var activeLayerCount: Int {
        snapshot.layers.count + (snapshot.piano.isActive ? 1 : 0)
    }

    public var hasLayers: Bool { activeLayerCount > 0 }

    public var isPlaying: Bool { snapshot.phase == .playing }

    /// 混音条标题：加载中（无层出声）/ 播放中 / 暂停 / 定时后保留（`.idle` 一般无层）。
    /// 12-21：`.preparing` 不得再说「正在播放」；只有至少一层真正出声（`.playing`）才是播放中。
    public var mixBarTitle: String {
        let count = activeLayerCount
        switch snapshot.phase {
        case .preparing:
            return SleepCopy.mixBarPreparing(count)
        case .playing:
            return SleepCopy.mixBarPlaying(count)
        case .paused:
            return SleepCopy.mixBarPaused(count)
        case .retainedAfterTimer:
            return SleepCopy.mixBarRetained(count)
        case .idle:
            return snapshot.layers.isEmpty ? "" : SleepCopy.mixBarRetained(count)
        }
    }

    /// 混音条摘要：当前已开层名（目录顺序）+ 钢琴层，` + ` 连接。
    public var mixBarSummary: String {
        var names = snapshot.layers.compactMap { sound($0.id)?.name }
        if snapshot.piano.isActive { names.append(SleepCopy.pianoName) }
        return SleepCopy.mixBarSummary(names)
    }

    /// 当前钢琴曲文案（无曲目为 nil；文案模板在 SleepCopy）。
    public var pianoCurrentText: String? {
        guard let current = snapshot.piano.current else { return nil }
        return SleepCopy.pianoCurrent(current.title, current.artist)
    }

    /// 下一首文案（无下一首为 nil）。
    public var pianoNextText: String? {
        guard let next = snapshot.piano.next else { return nil }
        return SleepCopy.pianoTrackMeta(next.title, next.artist)
    }

    /// 顺序/随机按钮文案（文案在 SleepCopy）。
    public var pianoModeText: String {
        SleepCopy.pianoModeLabel(snapshot.piano.mode.rawValue)
    }

    public var mixBarToggleSymbol: String { isPlaying ? "pause.fill" : "play.fill" }
    public var mixBarToggleLabel: String {
        if snapshot.phase == .preparing { return SleepCopy.loadingLabel }
        return isPlaying ? SleepCopy.mixBarPauseLabel : SleepCopy.mixBarPlayLabel
    }

    public var presets: [SleepPreset] { snapshot.allPresets }

    /// 最小切片的自定义组合只含白噪音层；钢琴打开时隐藏保存入口，避免存出缺少钢琴的“组合”。
    public var canSavePreset: Bool { !snapshot.layers.isEmpty && !snapshot.piano.isActive }

    /// 组合卡副行：内置用目录里的手写文案；自定义由当前声音名按 `SleepCopy.presetCaption` 拼。
    public func presetCaption(_ preset: SleepPreset) -> String {
        guard preset.isCustom else { return preset.caption }
        let names = preset.mix.compactMap { sound($0.soundID)?.name }
        return SleepCopy.presetCaption(names, count: preset.mix.count)
    }

    /// 选中态 = 该组合里的层全部处于打开状态（与旧卡片口径一致）。
    public func presetIsSelected(_ preset: SleepPreset) -> Bool {
        !preset.mix.isEmpty && preset.mix.allSatisfy { snapshot.isOn($0.soundID) }
    }

    public var footerUsage: String {
        SleepCopy.footerUsage(downloaded: snapshot.assets.downloaded.count,
                              localBytes: snapshot.assets.downloadBytes,
                              cacheBytes: snapshot.assets.cacheBytes)
    }

    public var timerIsActive: Bool {
        if case .none = snapshot.timer { return false }
        return true
    }

    public var timerIsFading: Bool { snapshot.timer.isFading }

    /// 定时按钮文案：无定时→「定时」；定时中→`m:ss`（由 JZCore 规则从 `endsAt` 算）；淡出中→「淡出中」。
    public func timerButtonLabel(at now: Date) -> String {
        switch snapshot.timer {
        case .none:
            return SleepCopy.timerButton
        case .scheduled:
            let remaining = SleepTimerRules.remainingSeconds(endsAt: snapshot.timer.endsAt, now: now)
            return SleepCopy.timerCountdown(remaining)
        case .fading:
            return SleepCopy.timerFading
        }
    }

    // MARK: - 初始空快照（`start()` 之前；不构造任何目录/组合数据）

    private static let emptySnapshot = SleepSnapshot(
        categories: [],
        sounds: [],
        builtInPresets: [],
        customPresets: [],
        layers: [],
        levels: [:],
        phase: .idle,
        timer: .none,
        assets: .empty,
        notice: nil,
        piano: .inactive
    )
}
