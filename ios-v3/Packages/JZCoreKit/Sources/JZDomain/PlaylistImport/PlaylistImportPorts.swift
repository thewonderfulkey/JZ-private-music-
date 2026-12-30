import Foundation
import JZCore

/// 四平台歌单适配器（JZNetwork 实现；JZDomain 只定义端口与纯解析）。
///
/// 约定：
/// - 只取数与映射；不做入库/替换/截断/保存（这些由 `PlaylistImportEngine` 唯一负责）；
/// - `before` 是本次导入的**总 deadline**；每步请求用 `Deadline.after(TimeBudget.xxx).capped(by: before)`；
/// - 403/429 映射 `ImportFailureCode.rateLimited` 并立即返回，不重试；
/// - 任何必要步骤失败 → 整次返回 `.failure`（不返回半份草稿；引擎不落盘）；
/// - `progress` 可 `await` 调用（顺序有保证）。
public protocol PlaylistImportAdapting: Sendable {
    var platform: MusicPlatform { get }
    func fetch(_ link: PlaylistLink,
               before deadline: Deadline,
               progress: @escaping @Sendable (PlaylistImportProgress) async -> Void)
        async -> Result<PlaylistImportDraft, AppFailure>
}

/// 歌单导入唯一入口（UI/App 只依赖它；G20/G33：Features 不得构造引擎/读文件）。
///
/// busy/取消语义：
/// - 导入进行中再次 `importLink` → `.failure(.unknown(ImportFailureCode.busy))`；
/// - 导入进行中 `remove/removeAll` → `.failure(.unknown(ImportFailureCode.busy))`（不并发写）；
/// - `cancelImport()` 取消当前导入：该次 `importLink` 返回 `.failure(.cancelled)`，不落盘、不改旧快照；
/// - 失败/取消后 `activeImport` 清空，可立即再次导入；
/// - `remove(id:)` 对不存在 ID 幂等成功；写盘失败返回 `.failure` 且内存不变。
public protocol PlaylistImportServing: Sendable {
    /// 幂等：读盘（必要时一次性迁移旧 `my_playlists.json` → `Data/ImportedPlaylists.json`）并准备状态。
    func start() async
    func playlists() async -> [ImportedPlaylist]
    func summaries() async -> [ImportedPlaylistSummary]
    func playlist(id: String) async -> ImportedPlaylist?
    /// 唯一导入入口：识别长链/白名单短链 → 适配器 → 校验/去重/截断 → 替换旧快照 → 原子保存 → 成功才发布。
    func importLink(_ text: String) async -> Result<PlaylistImportResult, AppFailure>
    func cancelImport() async
    func remove(id: String) async -> Result<Void, AppFailure>
    func removeAll() async -> Result<Void, AppFailure>
    /// 订阅当前全部快照（先补发当前值，之后每次成功变更再发）。
    func updates() async -> AsyncStream<[ImportedPlaylist]>
    /// 导入进度流（订阅时补发最近一条；阶段映射文案在 UI 层用 `PlaylistImportCopy`）。
    func importProgress() async -> AsyncStream<PlaylistImportProgress>
    /// 只读取数（T80 助眠钢琴精选源用）：走与 `importLink` 相同的短链解析/适配器，但不校验入库、
    /// 不写 `Data/ImportedPlaylists.json`、不发导入进度、不改用户歌单；与导入互斥（busy）。
    func fetchPublicDraft(_ text: String) async -> Result<PlaylistImportDraft, AppFailure>
}

public extension PlaylistImportServing {
    /// 默认实现：不支持只读取数的服务（demo 假服务）明确失败，不冒充取到数据。
    func fetchPublicDraft(_ text: String) async -> Result<PlaylistImportDraft, AppFailure> {
        _ = text
        return .failure(.unknown(ImportFailureCode.platformUnsupported))
    }
}

/// 旧版 `Documents/my_playlists.json` 的只读口（一次性迁移用；不写旧文件）。
///
/// 默认实现 `FileStoreLegacyPlaylistReader` 走同一个 `FileStore`：`FileStoreLive` 以 Documents 为根，
/// `LegacyLayout.containerRelativePath("Documents/my_playlists.json") == "my_playlists.json"`。
/// 新文件 `Data/ImportedPlaylists.json` 已存在时引擎不会调用它（不重导）。
public protocol LegacyPlaylistReading: Sendable {
    /// 旧文件不存在 → nil；存在 → 原始 JSON 字节（`[ImportedPlaylist]`）；读失败 → throw。
    func legacyPlaylistData() async throws(AppFailure) -> Data?
}

public struct FileStoreLegacyPlaylistReader: LegacyPlaylistReading {
    private let files: any FileStore
    private let path: String

    public init(files: any FileStore,
                path: String = LegacyLayout.containerRelativePath(LegacyLayout.importedPlaylists)) {
        self.files = files
        self.path = path
    }

    public func legacyPlaylistData() async throws(AppFailure) -> Data? {
        do {
            return try await files.read(at: path)
        } catch let failure as AppFailure where failure == .fileMissing {
            return nil
        } catch let failure as AppFailure {
            throw failure
        } catch {
            throw AppFailure.unknown("playlist-legacy-read")
        }
    }
}
