import Foundation
import JZCore

/// 助眠资产双层存储：播放缓存（cache）与用户下载（downloads）。
///
/// 口径（v3-M7 计划 §9.1 / 调研 §4.7）：
/// - 播放优先级 downloads > cache > 在线取流；cache 命中即 `touch`（LRU 保护）；
/// - 离线且本地没有 → 抛 `.offline` 且零请求；
/// - 在线取流：`Deadline.after(TimeBudget.sleepAsset)` → `SleepAssetRules.validate` → 只写 cache →
///   LRU trim 到 `cacheLimit`（默认 `SleepPolicies.cacheMaxBytes`）；不标 downloaded；
/// - `download`：校验通过后写 downloads，成功后删同名 cache；失败不落文件、不标 downloaded；
///   不自动 trim downloads；downloads 命中则跳过、下载中合并同一结果；
/// - `downloadCategory`：按 `SleepCatalog.sounds(in:)` 顺序逐条；跳过 downloads 命中/下载中；单条失败继续；
/// - 删除边界：`removeDownload` 只删 downloads 单条；`removeAllDownloads` 只清 downloads；
///   `clearCache` 只清 cache；
/// - 文件名/占用/LRU/校验规则全部复用 `SleepAssetRules`（唯一扩展名与阈值源在 JZCore）。
///
/// 诊断（§9.3，`sleep.notice:*` 由 SleepEngine 发，本类不发）：
/// `sleep.asset:playable:download|cache|remote|offline`、`sleep.asset:playable:failed:<id>:<reason>`、
/// `sleep.asset:download:ok:<id>`、`sleep.asset:download:failed:<id>:<reason>`、
/// `sleep.asset:category:ok=N,failed=M`、`sleep.asset:cache:trimmed=N`、
/// `sleep.asset:refresh:downloaded=N,cacheBytes=N`、`sleep.asset:cache:cleared`、
/// `sleep.asset:downloads:removed`。
public actor SleepAssetStore: SleepAssetStoring {
    private let files: any SleepAssetFilePort
    private let transport: any HTTPTransport
    private let network: any NetworkStatusPort
    private let source: any SleepSourceAdapting
    private let diagnostics: (any DiagnosticsPort)?
    private let cacheLimit: Int64
    private let maxAssetBytes: Int64

    private var current: SleepAssetStatus = .empty
    private var directoriesReady = false
    private var downloading: Set<SleepSoundID> = []
    private var continuations: [UUID: AsyncStream<SleepAssetStatus>.Continuation] = [:]

    /// 同 soundID 并发取流合并：首个调用取流，其余挂起等同一结果（actor 重入安全）。
    private var fetchWaiters: [SleepSoundID: [CheckedContinuation<Result<URL, AppFailure>, Never>]] = [:]
    /// 同 soundID 并发下载合并：首个调用下载，其余等同一结果。
    private var downloadWaiters: [SleepSoundID: [CheckedContinuation<Result<Void, AppFailure>, Never>]] = [:]

    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)"

    /// - Parameters:
    ///   - cacheLimit / maxAssetBytes：生产恒取 `SleepPolicies` 默认值；仅测试注入小上限覆盖 LRU/超限分支。
    public init(
        files: any SleepAssetFilePort,
        transport: any HTTPTransport,
        network: any NetworkStatusPort,
        source: any SleepSourceAdapting,
        diagnostics: (any DiagnosticsPort)? = nil,
        cacheLimit: Int64 = SleepPolicies.cacheMaxBytes,
        maxAssetBytes: Int64 = SleepPolicies.maxAssetBytes
    ) {
        self.files = files
        self.transport = transport
        self.network = network
        self.source = source
        self.diagnostics = diagnostics
        self.cacheLimit = cacheLimit
        self.maxAssetBytes = maxAssetBytes
    }

    // MARK: - 查询 / 订阅 / 重扫

    /// 当前快照（不扫盘；由 `refresh` 与各写操作后的发布更新）。
    public func status() async -> SleepAssetStatus { current }

    /// 重扫两个目录并发布；状态变化才向 `changes()` 订阅者 emit；始终记一条 refresh 诊断。
    public func refresh() async -> SleepAssetStatus {
        do {
            try await ensureReady()
        } catch let failure {
            diagnostics?.record("sleep.asset:refresh:failed:\(SleepAssetFailureReason.token(for: failure))",
                                level: .warning)
        }
        await publishStatus()
        let snapshot = current
        diagnostics?.record(
            "sleep.asset:refresh:downloaded=\(snapshot.downloaded.count),cacheBytes=\(snapshot.cacheBytes)",
            level: .info
        )
        return snapshot
    }

    /// 订阅：先 yield 当前快照，之后每次状态变化 yield 一次（不变不发）；终止时摘掉 continuation。
    public func changes() async -> AsyncStream<SleepAssetStatus> {
        let snapshot = current
        return AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(snapshot)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    // MARK: - 取流（downloads > cache > 在线）

    public func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        let name = SleepAssetRules.fileName(id: sound.id.rawValue, fileExtension: sound.fileExtension)

        // 1) downloads 优先：命中不 touch cache、不请求。
        if let url = await downloadedURL(name: name) {
            diagnostics?.record("sleep.asset:playable:download", level: .info)
            return url
        }

        // 2) 同 id 下载中：先等同一下载完成（共享本次远程结果；也避免返回随后被 download
        //    删掉的 cache 路径）。下载失败时 download 不落 downloads、不删 cache，继续走本地/在线。
        if downloadWaiters[sound.id] != nil {
            await waitForInFlightDownload(sound.id)
            if let url = await downloadedURL(name: name) {
                diagnostics?.record("sleep.asset:playable:download", level: .info)
                return url
            }
        }

        // 3) cache：命中即 touch（LRU 保护）后返回。
        if await files.exists(.cache, name: name) {
            await files.touch(.cache, name: name)
            if let url = await files.url(.cache, name: name) {
                diagnostics?.record("sleep.asset:playable:cache", level: .info)
                return url
            }
        }

        // 4) 离线且非本地 → .offline；此处短路，不取 URL、不发请求。
        if await network.isOffline() {
            diagnostics?.record("sleep.asset:playable:offline", level: .warning)
            throw AppFailure.offline
        }

        // 5) 同 id in-flight 合并：并发调用共享一次取流（检查与登记之间无 await，重入安全）。
        if fetchWaiters[sound.id] != nil {
            let result: Result<URL, AppFailure> = await withCheckedContinuation { continuation in
                fetchWaiters[sound.id, default: []].append(continuation)
            }
            switch result {
            case .success(let url): return url
            case .failure(let failure): throw failure
            }
        }
        fetchWaiters[sound.id] = []
        let outcome = await fetchIntoCache(sound, name: name)
        let waiters = fetchWaiters.removeValue(forKey: sound.id) ?? []
        for waiter in waiters { waiter.resume(returning: outcome) }
        switch outcome {
        case .success(let url): return url
        case .failure(let failure): throw failure
        }
    }

    /// 在线取流 → 校验 → 写 cache → LRU trim；只写 cache，不碰 downloads。
    private func fetchIntoCache(_ sound: SleepSound, name: String) async -> Result<URL, AppFailure> {
        do {
            try await ensureReady()
            let remoteURL = try source.url(for: sound)
            let response = try await transport.send(
                HTTPRequest(method: .get, url: remoteURL, headers: ["User-Agent": Self.userAgent]),
                before: Deadline.after(TimeBudget.sleepAsset)
            )
            if let failure = SleepAssetRules.validate(status: response.status,
                                                      headers: response.headers,
                                                      body: response.body,
                                                      maxBytes: maxAssetBytes) {
                recordPlayableFailure(sound, failure)
                return .failure(failure)
            }
            try await files.writeAtomically(response.body, to: .cache, name: name)
            // 取流期间起/完成的下载：等它落定；若 downloads 已有同文件则以 downloads 为准，
            // 删掉刚写的 cache 副本（避免返回随后会被 download 删掉的 cache 路径）。
            await waitForInFlightDownload(sound.id)
            if let downloaded = await downloadedURL(name: name) {
                await files.remove(.cache, name: name)
                await publishStatus()
                diagnostics?.record("sleep.asset:playable:download", level: .info)
                return .success(downloaded)
            }
            await trimCache()
            guard let url = await files.url(.cache, name: name) else {
                // 写后拿不到可用 URL（异常端口）：回滚该 cache 文件，不返回坏路径。
                await files.remove(.cache, name: name)
                await publishStatus()
                recordPlayableFailure(sound, .fileMissing)
                return .failure(.fileMissing)
            }
            diagnostics?.record("sleep.asset:playable:remote", level: .info)
            await publishStatus()
            return .success(url)
        } catch let failure {
            recordPlayableFailure(sound, failure)
            return .failure(failure)
        }
    }

    /// LRU：只对 cache 计算总量并按 `modifiedAt` 升序删到 ≤ `cacheLimit`；downloads 永不自动淘汰。
    private func trimCache() async {
        let listed = await files.list(.cache)
        let plan = SleepAssetRules.evictionPlan(files: facts(listed), limit: cacheLimit)
        guard !plan.isEmpty else { return }
        for name in plan {
            await files.remove(.cache, name: name)
        }
        diagnostics?.record("sleep.asset:cache:trimmed=\(plan.count)", level: .info)
        await publishStatus()
    }

    // MARK: - 下载

    public func download(_ sound: SleepSound) async -> Result<Void, AppFailure> {
        let name = SleepAssetRules.fileName(id: sound.id.rawValue, fileExtension: sound.fileExtension)

        // downloads 命中：跳过，不重下、不请求。
        if await files.exists(.downloads, name: name) {
            await publishStatus()
            return .success(())
        }
        // 同 id 下载中：join 同一结果。
        if downloadWaiters[sound.id] != nil {
            let result: Result<Void, AppFailure> = await withCheckedContinuation { continuation in
                downloadWaiters[sound.id, default: []].append(continuation)
            }
            return result
        }
        // 离线：不发请求，直接失败。
        if await network.isOffline() {
            recordDownloadFailure(sound, .offline)
            return .failure(.offline)
        }

        downloadWaiters[sound.id] = []
        downloading.insert(sound.id)
        await publishStatus()

        let result = await performDownload(sound, name: name)
        switch result {
        case .success:
            // 下载成功：删同名 cache 副本（旧行为）；不 trim downloads。
            await files.remove(.cache, name: name)
            diagnostics?.record("sleep.asset:download:ok:\(sound.id.rawValue)", level: .info)
        case .failure(let failure):
            recordDownloadFailure(sound, failure)
        }
        downloading.remove(sound.id)
        let waiters = downloadWaiters.removeValue(forKey: sound.id) ?? []
        for waiter in waiters { waiter.resume(returning: result) }
        await publishStatus()
        return result
    }

    /// 远程取流 → 校验 → 写 downloads；失败不落文件、不动 cache。
    private func performDownload(_ sound: SleepSound, name: String) async -> Result<Void, AppFailure> {
        do {
            try await ensureReady()
            let remoteURL = try source.url(for: sound)
            let response = try await transport.send(
                HTTPRequest(method: .get, url: remoteURL, headers: ["User-Agent": Self.userAgent]),
                before: Deadline.after(TimeBudget.sleepAsset)
            )
            if let failure = SleepAssetRules.validate(status: response.status,
                                                      headers: response.headers,
                                                      body: response.body,
                                                      maxBytes: maxAssetBytes) {
                return .failure(failure)
            }
            try await files.writeAtomically(response.body, to: .downloads, name: name)
            return .success(())
        } catch let failure {
            return .failure(failure)
        }
    }

    /// 整类顺序下载：按 `SleepCatalog.sounds(in:)` 顺序逐条；跳过 downloads 命中/下载中；单条失败继续。
    /// 返回失败 map；`ok` 计非失败条数（含 downloads 命中/下载中跳过），`ok + failed == 该分类总数`。
    public func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure] {
        var failures: [SleepSoundID: AppFailure] = [:]
        var ok = 0
        for sound in SleepCatalog.sounds(in: category) {
            let name = SleepAssetRules.fileName(id: sound.id.rawValue, fileExtension: sound.fileExtension)
            if await files.exists(.downloads, name: name) {
                ok += 1
                continue
            }
            if downloading.contains(sound.id) || downloadWaiters[sound.id] != nil {
                ok += 1
                continue
            }
            switch await download(sound) {
            case .success:
                ok += 1
            case .failure(let failure):
                failures[sound.id] = failure
            }
        }
        let level: DiagnosticLevel = failures.isEmpty ? .info : .warning
        diagnostics?.record("sleep.asset:category:ok=\(ok),failed=\(failures.count)", level: level)
        await publishStatus()
        return failures
    }

    // MARK: - 删除 / 清理边界

    /// 只删 downloads 对应单条；cache 不动；未知 soundID 为 no-op。
    public func removeDownload(_ id: SleepSoundID) async {
        guard let sound = SleepCatalog.find(id) else { return }
        let name = SleepAssetRules.fileName(id: sound.id.rawValue, fileExtension: sound.fileExtension)
        guard await files.exists(.downloads, name: name) else { return }
        await files.remove(.downloads, name: name)
        diagnostics?.record("sleep.asset:downloads:removed", level: .info)
        await publishStatus()
    }

    /// 只清 downloads；cache 不动。
    public func removeAllDownloads() async {
        await files.removeAll(.downloads)
        diagnostics?.record("sleep.asset:downloads:removed", level: .info)
        await publishStatus()
    }

    /// 只清 cache；downloads 不动。
    public func clearCache() async {
        await files.removeAll(.cache)
        diagnostics?.record("sleep.asset:cache:cleared", level: .info)
        await publishStatus()
    }

    // MARK: - 状态计算 / 发布 / 诊断

    private func computeStatus() async -> SleepAssetStatus {
        let downloadFiles = await files.list(.downloads)
        let cacheFiles = await files.list(.cache)
        let downloadUsage = SleepAssetRules.usage(files: facts(downloadFiles))
        let cacheUsage = SleepAssetRules.usage(files: facts(cacheFiles))
        // downloaded 只认已知 catalog soundID 且文件名 = <id>.<catalog ext> 的 downloads 文件。
        let downloadNames = Set(downloadFiles.map(\.name))
        var downloaded: Set<SleepSoundID> = []
        for sound in SleepCatalog.all {
            let name = SleepAssetRules.fileName(id: sound.id.rawValue, fileExtension: sound.fileExtension)
            if downloadNames.contains(name), SleepAssetRules.isPlayableFile(name) {
                downloaded.insert(sound.id)
            }
        }
        return SleepAssetStatus(downloaded: downloaded, downloading: downloading,
                                downloadBytes: downloadUsage.bytes, cacheBytes: cacheUsage.bytes)
    }

    /// 重算并发布；状态不变则不 emit。
    private func publishStatus() async {
        let snapshot = await computeStatus()
        guard snapshot != current else { return }
        current = snapshot
        for continuation in continuations.values {
            continuation.yield(snapshot)
        }
    }

    /// downloads 命中才返回本地 URL（不存在 / 端口拿不到 URL 均视为未命中）。
    private func downloadedURL(name: String) async -> URL? {
        guard await files.exists(.downloads, name: name) else { return nil }
        return await files.url(.downloads, name: name)
    }

    /// 有同 id 下载在进行则挂起等它结束；无进行中下载立即返回（检查与登记之间无 await）。
    private func waitForInFlightDownload(_ id: SleepSoundID) async {
        guard downloadWaiters[id] != nil else { return }
        let _: Result<Void, AppFailure> = await withCheckedContinuation { continuation in
            downloadWaiters[id, default: []].append(continuation)
        }
    }

    private func ensureReady() async throws(AppFailure) {
        guard !directoriesReady else { return }
        try await files.ensureDirectories()
        directoriesReady = true
    }

    private func removeContinuation(_ id: UUID) {
        continuations[id] = nil
    }

    private func facts(_ listed: [SleepAssetFile]) -> [SleepAssetRules.FileFacts] {
        listed.map {
            SleepAssetRules.FileFacts(name: $0.name, bytes: $0.bytes, modifiedAt: $0.modifiedAt)
        }
    }

    private func recordPlayableFailure(_ sound: SleepSound, _ failure: AppFailure) {
        diagnostics?.record(
            "sleep.asset:playable:failed:\(sound.id.rawValue):\(SleepAssetFailureReason.token(for: failure))",
            level: .warning
        )
    }

    private func recordDownloadFailure(_ sound: SleepSound, _ failure: AppFailure) {
        diagnostics?.record(
            "sleep.asset:download:failed:\(sound.id.rawValue):\(SleepAssetFailureReason.token(for: failure))",
            level: .warning
        )
    }
}

// MARK: - 预热（同文件扩展：G06 actor 体 ≤400 行；可访问 actor 同文件 private 成员）

extension SleepAssetStore {
    /// 预热一批声音：按 `SleepPolicies.prefetchConcurrency` 分批并发，只写 cache；
    /// 已下载/已缓存/离线跳过；同 id 与 `playableFile`/其它预热共享 in-flight；失败返回清单但不抛。
    /// 不标 downloaded、不写 downloads、不发 notice（调用方 SleepEngine 只记 `sleep.warmup:*` 诊断）。
    public func prefetch(_ sounds: [SleepSound]) async -> [SleepSoundID: AppFailure] {
        guard !sounds.isEmpty else { return [:] }
        if await network.isOffline() {
            diagnostics?.record("sleep.asset:prefetch:offline", level: .info)
            return [:]
        }
        var failures: [SleepSoundID: AppFailure] = [:]
        let limit = max(1, SleepPolicies.prefetchConcurrency)
        var index = 0
        while index < sounds.count {
            if Task.isCancelled { break }
            let end = min(index + limit, sounds.count)
            let batch = Array(sounds[index..<end])
            await withTaskGroup(of: (SleepSoundID, AppFailure?).self) { group in
                for sound in batch {
                    group.addTask { [self] in
                        let failure = await self.prefetchOne(sound)
                        return (sound.id, failure)
                    }
                }
                for await outcome in group {
                    if let failure = outcome.1 { failures[outcome.0] = failure }
                }
            }
            index = end
        }
        if !failures.isEmpty {
            diagnostics?.record("sleep.asset:prefetch:failed=\(failures.count)", level: .warning)
        }
        return failures
    }

    /// 单条预热：本地已有/离线 → 跳过；否则走同一 `playableFile`（共享 fetchWaiters/校验/原子写/LRU）。
    private func prefetchOne(_ sound: SleepSound) async -> AppFailure? {
        if Task.isCancelled { return nil }
        let name = SleepAssetRules.fileName(id: sound.id.rawValue, fileExtension: sound.fileExtension)
        if await downloadedURL(name: name) != nil { return nil }
        if await files.exists(.cache, name: name) { return nil }
        if await network.isOffline() { return nil }
        do {
            _ = try await playableFile(for: sound)
            return nil
        } catch let failure {
            return failure
        }
    }
}

// MARK: - 诊断原因 token（纯映射；不参与判断）

/// 把 `AppFailure` 映射成诊断短 token（技术细节只进诊断，不进用户文案）。
private enum SleepAssetFailureReason {
    static func token(for failure: AppFailure) -> String {
        switch failure {
        case .offline: return "offline"
        case .timeout: return "timeout"
        case .cancelled: return "cancelled"
        case .decodeFailed: return "decode"
        case .verifyFailed: return "verify"
        case .fakeHTTP200: return "markup"
        case .encryptedRejected: return "encrypted"
        case .httpStatus(let status): return "http\(status)"
        case .fileMissing: return "file"
        case .diskFull: return "disk"
        case .permissionDenied: return "permission"
        case .noSource: return "source"
        case .unknown(let tag):
            if tag == "sleep-asset-too-large" { return "size" }
            if tag == "sleep-url" { return "source" }
            return "unknown"
        default:
            return "unknown"
        }
    }
}
