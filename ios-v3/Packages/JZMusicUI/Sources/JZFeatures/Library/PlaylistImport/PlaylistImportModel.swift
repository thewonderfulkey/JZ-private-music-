import Foundation
import Observation
import JZCore
import JZDomain

/// 歌单导入 / 我的歌单的唯一视图状态入口（M8-6 IMP；G20/G22）。
///
/// 只包 `PlaylistImportServing`（唯一引擎端口）+ `ClipboardReading`（只读剪贴板文本）：
/// 不构造引擎、不读文件、不联网、不缓存歌单列表；`summaries`/`current` 都是引擎投影（不是第二真值源）。
///
/// - `start()` 幂等：转发 `serving.start()`（读盘 + 一次性旧歌单迁移，由引擎负责），订阅
///   `updates()`/`importProgress()`，再读一次投影。
/// - 写操作（导入/取消/删除/清空）全部转发唯一引擎；成功后 `summaries` 随引擎 `updates()` 更新，
///   并回调 `onChanged`（App 组合根接到 `DiscoverModel.retry(.myPlaylists)`，不轮询）。
/// - 导入成功不自动播放、不改当前队列（仅入库 + 成功提示）；文案统一来自
///   `PlaylistImportCopy`（正常态）/`FailureCopy`（失败态）（G15）。
@MainActor
@Observable
public final class PlaylistImportModel {
    /// 全部已导入歌单的轻量投影（顺序 = 引擎文件顺序：最新导入在前）。
    public private(set) var summaries: [ImportedPlaylistSummary] = []
    /// 当前详情页的完整快照（`open(_:)` 载入；引擎变更时重读；被删除/不存在 → nil）。
    public private(set) var current: ImportedPlaylist?
    /// 当前详情页请求的 id（区分「还没读完」与「确实不存在」）。
    public private(set) var selectedID: String?
    /// 是否已针对 `selectedID` 完成一次读取（false=加载中；true 且 `current == nil` = 歌单不存在）。
    public private(set) var currentLoaded = false
    /// 是否正在导入（导入按钮禁用 / 进度行显示 / 删除清空禁用）。
    public private(set) var isImporting = false
    /// 导入进度（唯一来源 = 引擎 `PlaylistImportServing.importProgress()` 流；只在导入中显示）。
    /// 命名 `importProgress` 与下载进度（`DownloadProgress`/`.progress`）区分开（G18 下载进度单源）。
    public private(set) var importProgress: PlaylistImportProgress?
    /// 最近一次失败/提示文案（`FailureCopy`/`PlaylistImportCopy`；导入页内联展示，详情删除失败弹窗）。
    public private(set) var alertText: String?
    /// 最近一次成功/提示文案（`PlaylistImportCopy`；导入页内联展示）。
    public private(set) var successText: String?
    /// 输入框草稿（仅 UI 状态，不落盘；`pasteFromClipboard()` 写入；导入成功后清空）。
    public var linkText: String = ""

    private let serving: any PlaylistImportServing
    private let clipboard: any ClipboardReading
    /// 数据变更回调（导入/删除/清空成功或引擎发布后触发；由 App 组合根接到 `DiscoverModel.retry(.myPlaylists)`）。
    private let onChanged: () -> Void

    @ObservationIgnored private var started = false
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var progressTask: Task<Void, Never>?

    public init(serving: any PlaylistImportServing,
                clipboard: any ClipboardReading,
                onChanged: @escaping () -> Void = {}) {
        self.serving = serving
        self.clipboard = clipboard
        self.onChanged = onChanged
    }

    // MARK: - 启动 / 投影

    /// 幂等：读盘/迁移由引擎负责；订阅变更流与进度流后读取当前投影。
    public func start() async {
        guard !started else { return }
        started = true
        await serving.start()
        let updates = await serving.updates()
        updatesTask = Task { [weak self] in
            for await list in updates {
                guard let self else { return }
                self.apply(list)
            }
        }
        let progressStream = await serving.importProgress()
        progressTask = Task { [weak self] in
            for await next in progressStream {
                guard let self else { return }
                if self.isImporting { self.importProgress = next }
            }
        }
        await refresh()
    }

    /// 重读引擎投影（`playlists()` 一次取回摘要与当前详情；不涉及网络）。
    public func refresh() async {
        apply(await serving.playlists())
    }

    /// 打开详情：按 id 载入完整快照（引擎内存/磁盘读，零网络）；被删除/不存在时 `current` 为 nil。
    public func open(_ id: String) async {
        selectedID = id
        currentLoaded = false
        current = nil
        alertText = nil
        let loaded = await serving.playlist(id: id)
        guard selectedID == id else { return }
        current = loaded
        currentLoaded = true
    }

    private func apply(_ list: [ImportedPlaylist]) {
        summaries = list.map(\.summary)
        if let selectedID {
            current = list.first { $0.id == selectedID }
            currentLoaded = true
        }
    }

    // MARK: - 导入

    /// 导入当前输入框里的链接。整次成功才落盘；失败/取消保留旧快照；不自动播放、不改队列。
    public func importLink() async {
        let text = trimmedLink
        guard !text.isEmpty, !isImporting else { return }
        isImporting = true
        alertText = nil
        successText = nil
        importProgress = nil
        defer {
            isImporting = false
            importProgress = nil
        }
        switch await serving.importLink(text) {
        case .success(let imported):
            successText = PlaylistImportCopy.success(
                name: imported.playlist.name,
                count: imported.importedCount,
                reportedTotal: imported.reportedTotal,
                truncated: imported.truncated
            )
            linkText = ""
            await refresh()
            onChanged()
        case .failure(.cancelled):
            // 用户点「取消」：不落盘、不改旧快照，不当作错误弹文案。
            break
        case .failure(let failure):
            alertText = FailureCopy.message(for: failure)
        }
    }

    /// 读系统剪贴板文本填入输入框；剪贴板为空时给出提示（不改输入框）。
    public func pasteFromClipboard() async {
        guard let text = await clipboard.readText(),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            alertText = PlaylistImportCopy.clipboardEmpty
            successText = nil
            return
        }
        linkText = text
        alertText = nil
        successText = nil
    }

    /// 取消进行中的导入（引擎返回 `.failure(.cancelled)`，不落盘）。
    public func cancelImport() async {
        guard isImporting else { return }
        await serving.cancelImport()
    }

    // MARK: - 删除 / 清空

    /// 删除一个歌单（成功返回 true；失败保持旧状态并写 `alertText`）。
    @discardableResult
    public func remove(id: String) async -> Bool {
        guard !isImporting else {
            alertText = FailureCopy.message(for: .unknown(ImportFailureCode.busy))
            return false
        }
        alertText = nil
        successText = nil
        switch await serving.remove(id: id) {
        case .success:
            current = nil
            currentLoaded = selectedID != nil
            await refresh()
            onChanged()
            return true
        case .failure(let failure):
            alertText = FailureCopy.message(for: failure)
            return false
        }
    }

    /// 清空全部已导入歌单（清空确认后调用；成功返回 true；失败保持旧状态并写 `alertText`）。
    @discardableResult
    public func removeAll() async -> Bool {
        guard !isImporting else {
            alertText = FailureCopy.message(for: .unknown(ImportFailureCode.busy))
            return false
        }
        alertText = nil
        successText = nil
        switch await serving.removeAll() {
        case .success:
            current = nil
            await refresh()
            onChanged()
            return true
        case .failure(let failure):
            alertText = FailureCopy.message(for: failure)
            return false
        }
    }

    // MARK: - 提示

    /// 清掉失败/提示文案（详情删除失败弹窗关闭时调用）。
    public func clearAlert() {
        alertText = nil
    }

    /// 清掉上一次留下的瞬时提示（进入导入页时调用；不改输入框与数据）。
    public func clearNotices() {
        alertText = nil
        successText = nil
    }

    // MARK: - 视图只读投影

    public var trimmedLink: String {
        linkText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 导入按钮可点：输入非空且当前没有导入在进行。
    public var canImport: Bool {
        !trimmedLink.isEmpty && !isImporting
    }

    /// 当前进度文案（阶段 → `PlaylistImportCopy`；无进度时回退通用读取文案）。
    public var progressText: String {
        guard let importProgress else { return PlaylistImportCopy.importing }
        switch importProgress.stage {
        case .resolvingLink:
            return PlaylistImportCopy.resolving
        case .fetchingMetadata:
            return PlaylistImportCopy.loadingMetadata
        case .fetchingTracks:
            if let expected = importProgress.expected, expected > 0 {
                return PlaylistImportCopy.progressLoaded(importProgress.loaded, expected: expected)
            }
            return importProgress.loaded > 0
                ? PlaylistImportCopy.progressLoaded(importProgress.loaded, expected: nil)
                : PlaylistImportCopy.importingLarge
        case .saving:
            return PlaylistImportCopy.saving
        }
    }
}
