#if DEBUG
import Foundation
import JZCore
import JZDomain

/// UI 用例专用：歌单导入的 App 层假服务（仅 `#if DEBUG`；只在 `JZ_DEMO=1` 且带 `JZ_DEMO_PLAYLIST_IMPORT`
/// 时由 `AppContainer` 注入；Release 不编译、不读环境变量）。
///
/// 口径（与 `DemoSearch`/`DemoDiscoverSource` 一致，不碰产品层、G22 R5）：
/// - 实现同一个 `PlaylistImportServing` 接口，只换数据源：内存列表（不落盘、不联网、不建第二存储）；
/// - 默认不带 `JZ_DEMO_PLAYLIST_IMPORT` → 不注入（走真实引擎；空盘 → 发现页“我的歌单”隐藏，既有用例不变）；
/// - `JZ_DEMO_PLAYLIST_IMPORT=1`：预置 `Demo 我的歌单 001`（QQ，3 首）；`=2`：再预置 `Demo 我的歌单 002`
///   （网易，2 首）；`=empty`：空列表（验证空态 → 导入后出现）；
/// - 导入夹具（仅测试用假映射，不解析真实链接，不是第二套规则）：QQ/网易/酷我/酷狗 host 的文本映射到
///   确定性夹具；`9002` = 截断样例（`reportedTotal=1200`、3 首、`truncated=true`）；
///   其它文本 → `linkUnrecognized`（整次失败不落盘，旧列表不变）；同平台同 id 重复导入 = 替换并置顶；
/// - `JZ_DEMO_PLAYLIST_IMPORT_SLOW=1`：每阶段停 0.4s（UI 用例可观察进度行 / 取消）；默认瞬时完成。
actor DemoPlaylistImport: PlaylistImportServing {
    private struct Fixture {
        let platform: MusicPlatform
        let sourceID: String
        let name: String
        let creator: String
        let songs: [Track]
        let reportedTotal: Int?
        let truncated: Bool
    }

    private static let stampBase: Double = 1_800_000_000
    /// 夹具曲目时长（秒；非产品阈值，仅让列表有可读的 `03:2x` 时长）。
    private static let fixtureTrackLength: Double = 200

    private var lists: [ImportedPlaylist]
    private let isSlow: Bool
    private var nextStamp: Double

    private var importing = false
    private var cancelled = false

    private var updateContinuations: [UUID: AsyncStream<[ImportedPlaylist]>.Continuation] = [:]
    private var progressContinuations: [UUID: AsyncStream<PlaylistImportProgress>.Continuation] = [:]
    private var latestProgress: PlaylistImportProgress?

    init(seed: Int, slow: Bool) {
        self.lists = DemoPlaylistImport.seedLists(count: seed)
        self.isSlow = slow
        self.nextStamp = DemoPlaylistImport.stampBase + 100
    }

    /// 读环境变量决定是否注入 demo 假服务；未设置 `JZ_DEMO_PLAYLIST_IMPORT` → nil（走真实引擎）。
    static func fromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment)
        -> DemoPlaylistImport? {
        guard let raw = environment["JZ_DEMO_PLAYLIST_IMPORT"], !raw.isEmpty else { return nil }
        let seed: Int
        switch raw.lowercased() {
        case "empty", "0": seed = 0
        case "2": seed = 2
        default: seed = 1
        }
        let slow = environment["JZ_DEMO_PLAYLIST_IMPORT_SLOW"] == "1"
        return DemoPlaylistImport(seed: seed, slow: slow)
    }

    // MARK: - PlaylistImportServing：读

    func start() async {}

    func playlists() async -> [ImportedPlaylist] {
        lists
    }

    func summaries() async -> [ImportedPlaylistSummary] {
        lists.map(\.summary)
    }

    func playlist(id: String) async -> ImportedPlaylist? {
        lists.first { $0.id == id }
    }

    // MARK: - PlaylistImportServing：流

    func updates() async -> AsyncStream<[ImportedPlaylist]> {
        let (stream, continuation) = AsyncStream<[ImportedPlaylist]>.makeStream()
        let id = UUID()
        updateContinuations[id] = continuation
        continuation.yield(lists)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropUpdateContinuation(id) }
        }
        return stream
    }

    func importProgress() async -> AsyncStream<PlaylistImportProgress> {
        let (stream, continuation) = AsyncStream<PlaylistImportProgress>.makeStream()
        let id = UUID()
        progressContinuations[id] = continuation
        if let latestProgress { continuation.yield(latestProgress) }
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropProgressContinuation(id) }
        }
        return stream
    }

    // MARK: - PlaylistImportServing：导入 / 取消 / 删除

    func importLink(_ text: String) async -> Result<PlaylistImportResult, AppFailure> {
        guard !importing else {
            return .failure(.unknown(ImportFailureCode.busy))
        }
        importing = true
        cancelled = false
        defer { importing = false }

        emitProgress(PlaylistImportProgress(stage: .resolvingLink))
        if await pause() { return .failure(.cancelled) }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let fixture = Self.fixture(for: trimmed) else {
            return .failure(.unknown(ImportFailureCode.linkUnrecognized))
        }
        emitProgress(PlaylistImportProgress(stage: .fetchingMetadata, platform: fixture.platform))
        if await pause() { return .failure(.cancelled) }
        emitProgress(PlaylistImportProgress(stage: .fetchingTracks,
                                            platform: fixture.platform,
                                            loaded: fixture.songs.count,
                                            expected: fixture.reportedTotal ?? fixture.songs.count))
        if await pause() { return .failure(.cancelled) }

        nextStamp += 1
        let playlist = ImportedPlaylist(platform: fixture.platform.rawValue,
                                        sourceID: fixture.sourceID,
                                        name: fixture.name,
                                        creator: fixture.creator,
                                        cover: nil,
                                        songs: fixture.songs,
                                        importedAt: nextStamp)
        lists.removeAll { $0.id == playlist.id }
        lists.insert(playlist, at: 0)
        emitProgress(PlaylistImportProgress(stage: .saving, platform: fixture.platform))
        broadcast()
        return .success(PlaylistImportResult(playlist: playlist,
                                             reportedTotal: fixture.reportedTotal,
                                             truncated: fixture.truncated))
    }

    func cancelImport() async {
        cancelled = true
    }

    func remove(id: String) async -> Result<Void, AppFailure> {
        guard !importing else {
            return .failure(.unknown(ImportFailureCode.busy))
        }
        lists.removeAll { $0.id == id }
        broadcast()
        return .success(())
    }

    func removeAll() async -> Result<Void, AppFailure> {
        guard !importing else {
            return .failure(.unknown(ImportFailureCode.busy))
        }
        lists.removeAll()
        broadcast()
        return .success(())
    }

    // MARK: - 内部

    private func dropUpdateContinuation(_ id: UUID) {
        updateContinuations[id] = nil
    }

    private func dropProgressContinuation(_ id: UUID) {
        progressContinuations[id] = nil
    }

    private func emitProgress(_ progress: PlaylistImportProgress) {
        latestProgress = progress
        for continuation in progressContinuations.values {
            continuation.yield(progress)
        }
    }

    private func broadcast() {
        let current = lists
        for continuation in updateContinuations.values {
            continuation.yield(current)
        }
    }

    /// 慢模式停一拍（给 UI 用例观察进度/取消的窗口）；返回 true = 已被取消。
    private func pause() async -> Bool {
        guard isSlow else { return cancelled }
        do {
            try await Task.sleep(for: .milliseconds(400)) // gate-g01-ok 仅 DEBUG UI 假服务演示节奏（非产品阈值）
        } catch {
            return true
        }
        return cancelled
    }

    // MARK: - 确定性夹具（仅测试）

    private static func seedLists(count: Int) -> [ImportedPlaylist] {
        var lists: [ImportedPlaylist] = []
        if count >= 1 {
            lists.append(ImportedPlaylist(
                platform: MusicPlatform.qq.rawValue,
                sourceID: "demo-my-001",
                name: "Demo 我的歌单 001",
                creator: "Demo 用户",
                cover: nil,
                songs: tracks(platform: MusicPlatform.qq.rawValue, idPrefix: "demo-my-001",
                              title: "Demo 我的歌单曲", count: 3),
                importedAt: stampBase + 20
            ))
        }
        if count >= 2 {
            lists.append(ImportedPlaylist(
                platform: MusicPlatform.netease.rawValue,
                sourceID: "demo-my-002",
                name: "Demo 我的歌单 002",
                creator: "Demo 用户乙",
                cover: nil,
                songs: tracks(platform: MusicPlatform.netease.rawValue, idPrefix: "demo-my-002",
                              title: "Demo 我的歌单曲", start: 101, count: 2),
                importedAt: stampBase + 10
            ))
        }
        return lists
    }

    private static func fixture(for text: String) -> Fixture? {
        if text.contains("y.qq.com") {
            if text.contains("9002") {
                return Fixture(platform: .qq, sourceID: "9002", name: "Demo 大歌单 003",
                               creator: "Demo 分享者",
                               songs: tracks(platform: MusicPlatform.qq.rawValue,
                                             idPrefix: "demo-big-003", title: "Demo 大歌单曲", count: 3),
                               reportedTotal: 1200, truncated: true)
            }
            return Fixture(platform: .qq, sourceID: "9001", name: "Demo 导入歌单 002",
                           creator: "Demo 分享者",
                           songs: tracks(platform: MusicPlatform.qq.rawValue,
                                         idPrefix: "demo-import-002", title: "Demo 导入曲", count: 2),
                           reportedTotal: nil, truncated: false)
        }
        if text.contains("music.163.com") {
            return Fixture(platform: .netease, sourceID: "3778678", name: "Demo 导入网易歌单",
                           creator: "Demo 分享者",
                           songs: tracks(platform: MusicPlatform.netease.rawValue,
                                         idPrefix: "demo-import-nt", title: "Demo 导入网易曲", count: 2),
                           reportedTotal: nil, truncated: false)
        }
        if text.contains("kuwo.cn") {
            return Fixture(platform: .kuwo, sourceID: "1082685104", name: "Demo 导入酷我歌单",
                           creator: "Demo 分享者",
                           songs: tracks(platform: MusicPlatform.kuwo.rawValue,
                                         idPrefix: "demo-import-kw", title: "Demo 导入酷我曲", count: 2),
                           reportedTotal: nil, truncated: false)
        }
        if text.contains("kugou.com") {
            return Fixture(platform: .kugou, sourceID: "5988470", name: "Demo 导入酷狗歌单",
                           creator: "Demo 分享者",
                           songs: tracks(platform: MusicPlatform.kugou.rawValue,
                                         idPrefix: "demo-import-kg", title: "Demo 导入酷狗曲", count: 2),
                           reportedTotal: nil, truncated: false)
        }
        return nil
    }

    private static func tracks(platform: String, idPrefix: String, title: String,
                               start: Int = 1, count: Int) -> [Track] {
        (0..<count).map { offset in
            let number = start + offset
            let suffix = String(format: "%03d", number)
            return Track(platform: platform,
                         platformID: "\(idPrefix)-\(suffix)",
                         name: "\(title) \(suffix)",
                         singer: "Demo 歌手 \(number)",
                         album: "Demo 专辑 \(number)",
                         duration: fixtureTrackLength + Double(offset),
                         picURL: nil)
        }
    }
}
#endif
