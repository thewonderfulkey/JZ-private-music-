import Foundation
import JZCore

// MARK: - 混音（JZAudio 实现；只做节点/文件/音量/循环/事件，不做定时/权重/资产）

public protocol SleepMixerPort: Sendable {
    /// 装载并连接一个层（不启动 engine、不碰 audio session）。
    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure)
    /// 启动/恢复一个已装载层；`volume` 是引擎算好的最终音量。
    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure)
    func setVolume(_ id: SleepSoundID, volume: Float) async
    /// 停掉并卸下一个层（淡出结束后调用）。
    func stop(_ id: SleepSoundID) async
    /// 立即停全部节点（保留已装载文件；定时停/让位）。
    func stopAll() async
    func pauseAll() async
    /// 恢复全部已装载层（必要时重新启动 engine / 重新排队）。
    func resumeAll() async throws(AppFailure)
    func events() async -> AsyncStream<SleepMixerEvent>
}

// MARK: - 调度（JZPlatform 实现；引擎/视图不 sleep、不 Timer）

public protocol SleepScheduledTask: Sendable {
    func cancel()
}

public protocol SleepScheduling: Sendable {
    /// 一次性定时（到点回调；可取消）。
    func schedule(after: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask
    /// 周期节拍（层包络/淡出）；只在需要时开。
    func startTicker(interval: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask
}

// MARK: - 组合持久化

public protocol SleepPresetStoring: Sendable {
    func load() async -> [SleepPreset]
    func save(_ presets: [SleepPreset]) async throws(AppFailure)
}

// MARK: - 音源（U13 隔离：唯一持有 baseURL 的适配器）

public protocol SleepSourceAdapting: Sendable {
    func url(for sound: SleepSound) throws(AppFailure) -> URL
}

// MARK: - 资产（JZAudio 实现文件端口；JZDomain 实现双层缓存/下载/校验/LRU）

public enum SleepAssetArea: String, Sendable, Equatable {
    case cache
    case downloads
}

public struct SleepAssetFile: Equatable, Sendable {
    public let name: String
    public let bytes: Int64
    public let modifiedAt: Date

    public init(name: String, bytes: Int64, modifiedAt: Date) {
        self.name = name
        self.bytes = bytes
        self.modifiedAt = modifiedAt
    }
}

public protocol SleepAssetFilePort: Sendable {
    func ensureDirectories() async throws(AppFailure)
    func list(_ area: SleepAssetArea) async -> [SleepAssetFile]
    func exists(_ area: SleepAssetArea, name: String) async -> Bool
    func writeAtomically(_ data: Data, to area: SleepAssetArea, name: String) async throws(AppFailure)
    func touch(_ area: SleepAssetArea, name: String) async
    func remove(_ area: SleepAssetArea, name: String) async
    func removeAll(_ area: SleepAssetArea) async
    func url(_ area: SleepAssetArea, name: String) async -> URL?
}

public protocol SleepAssetStoring: Sendable {
    func status() async -> SleepAssetStatus
    func refresh() async -> SleepAssetStatus
    func changes() async -> AsyncStream<SleepAssetStatus>
    /// 下载 > 缓存 > 在线取流；离线且未下载/未缓存 → `.offline`（不发请求）。
    func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL
    /// 预热：只写 cache（不碰 downloads、不标 downloaded）；同 id 与点播/其它预热共享 in-flight；
    /// 离线跳过；失败静默（返回失败清单，不抛、不弹 notice）；并发上限 `SleepPolicies.prefetchConcurrency`。
    /// 默认 no-op（demo/测试替身不预热）；真实 `SleepAssetStore` 覆盖。
    func prefetch(_ sounds: [SleepSound]) async -> [SleepSoundID: AppFailure]
    func download(_ sound: SleepSound) async -> Result<Void, AppFailure>
    /// 整类顺序下载；单条失败不影响其余；返回失败清单。
    func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure]
    func removeDownload(_ id: SleepSoundID) async
    func removeAllDownloads() async
    func clearCache() async
}

// MARK: - 引擎对外（Feature 只读快照 + 发命令；G26 禁止 Feature 碰实现/端口）

public protocol SleepServing: Sendable {
    func snapshot() async -> SleepSnapshot
    func updates() async -> AsyncStream<SleepSnapshot>
    /// 懒启动：读自定义组合 + 扫资产 + 订阅变更/混音事件；不 acquire、不碰网络、不碰 session。
    func start() async
    func toggleLayer(_ id: SleepSoundID) async
    func setLevel(_ id: SleepSoundID, _ volume: Float) async
    func applyPreset(_ id: SleepPresetID) async
    /// 空 mix 拒绝返回 nil；空名由规则 → 「我的组合」；同名覆盖并置顶；写盘失败给 notice。
    func savePreset(name: String) async -> SleepPresetID?
    func deletePreset(_ id: SleepPresetID) async
    func resetMix() async
    /// 恢复保留混音/暂停恢复；无层为空操作。
    func play() async
    func pause() async
    func setTimer(minutes: Int?) async
    func download(_ id: SleepSoundID) async
    func downloadCategory(_ category: SleepCategoryID) async
    func removeDownload(_ id: SleepSoundID) async
    func removeAllDownloads() async
    func clearCache() async
    func dismissNotice() async
    /// 回前台/锁屏恢复后校准定时（按绝对时间处理超时/淡出进度）。
    func reconcile() async
    /// 预热当前分类 + 6 套内置组合层（进页/切分类触发；不占 owner、不碰 session/NowPlaying、失败静默）。
    /// T80：`category == .piano` 时改为按 TTL 刷新精选钢琴歌单快照（不占 owner、不碰 session/NowPlaying）。
    func prefetch(category: SleepCategoryID) async
    // MARK: - T80 助眠钢琴（在线公开歌单；与白噪音共用混音/音量/定时淡出）

    /// 开关钢琴层（开：按 TTL 刷新/读缓存 → 取当前曲流 → 播放并预取下一首；关：包络淡出后停）。
    func togglePiano() async
    /// 钢琴层音量（0…1；未开也可先调；立即按等响度/包络/主音量重算下发）。
    func setPianoLevel(_ volume: Float) async
    /// 下一首（列表循环；末尾回到开头，不自动停钢琴层）。
    func pianoSkip() async
    /// 换一批（只在本地快照池内按当前顺序跳到下一批开头，不联网刷新歌单）。
    func pianoNextBatch() async
    /// 顺序/随机切换（当前曲保持，其余重排；不立即重复当前曲）。
    func setPianoMode(_ mode: SleepPianoMode) async
}

public extension SleepAssetStoring {
    /// demo/测试替身默认不预热（真实 `SleepAssetStore` 必须覆盖）。
    func prefetch(_ sounds: [SleepSound]) async -> [SleepSoundID: AppFailure] { [:] }
}
