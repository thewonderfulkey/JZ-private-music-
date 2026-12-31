import Foundation
import JZCore

/// 下载唯一入口（FR-DL-001）：状态全在 `DownloadMachine` 里，本类只负责
/// 「读事件 → 让状态机迁移 → 执行副作用（解析/传输/验真/落盘/通知）」。
public actor DownloadEngine: DownloadServing {
    let streams: any QualityStreamServing
    let transport: any DownloadTransporting
    let files: any DownloadFilePort
    private let records: DownloadRecordStore
    let network: any DownloadNetworkPort
    let settings: any DownloadSettingsPort
    private let notifier: any DownloadNotifying
    let diagnostics: any DiagnosticsPort
    /// 取流种子来源（S2：B 站榜行下载经同一 `TrackSeedProviding` 解析四平台 seed；普通记录走默认实现）。
    let seeds: any TrackSeedProviding

    var machines: [DownloadID: DownloadMachine] = [:]
    var order: [DownloadID] = []
    private var continuations: [UUID: AsyncStream<[DownloadItem]>.Continuation] = [:]
    var lastProgress: [DownloadID: Double] = [:]
    var shareMachines: [DownloadID: DownloadMachine] = [:]
    var shareOrder: [DownloadID] = []
    var shareContinuations: [UUID: AsyncStream<[DownloadItem]>.Continuation] = [:]
    private var started = false
    private var startInFlight = false
    /// 启动加载期间来的并发 `start()`/`items()` 调用：等加载完成再返回，绝不返回半份空列表。
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var eventTask: Task<Void, Never>?

    public init(streams: any QualityStreamServing,
                transport: any DownloadTransporting,
                files: any DownloadFilePort,
                records: DownloadRecordStore,
                network: any DownloadNetworkPort,
                settings: any DownloadSettingsPort,
                notifier: any DownloadNotifying,
                diagnostics: any DiagnosticsPort,
                seeds: any TrackSeedProviding = IdentityTrackSeedProvider()) {
        self.streams = streams
        self.transport = transport
        self.files = files
        self.records = records
        self.network = network
        self.settings = settings
        self.notifier = notifier
        self.diagnostics = diagnostics
        self.seeds = seeds
    }

    // MARK: - 启动与对账

    public func start() async {
        if started { return }
        if startInFlight {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                startWaiters.append(continuation)
            }
            return
        }
        startInFlight = true
        // 启动清理遗留分享临时文件（只清系统临时目录 JZShare；用户下载目录不碰）。
        await files.cleanupShareTemps()
        let restored = await records.load()
        for item in restored {
            var machine = DownloadMachine(item: item)
            machines[item.id] = machine
            order.append(item.id)
            let effects = machine.reduce(.appRelaunched)
            machines[item.id] = machine
            await execute(effects, for: item.id)
        }
        subscribeTransport()
        for event in await transport.reconcile() {
            await handleTransfer(event)
        }
        await refreshFilePresence()
        await pump()
        started = true
        startInFlight = false
        let waiters = startWaiters
        startWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
        broadcast()
    }

    private func subscribeTransport() {
        guard eventTask == nil else { return }
        eventTask = Task { [weak self] in
            guard let self else { return }
            let stream = await self.transport.events()
            for await event in stream {
                await self.handleTransfer(event)
            }
        }
    }

    // MARK: - 对外命令

    public func enqueue(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        await start()
        if let existing = itemsInternal().first(where: { $0.track.id == track.id }) {
            switch existing.status {
            case .completed where !existing.fileMissing:
                return .alreadyDownloaded(existing.id)
            case .completed:
                return await retry(existing.id)
            case .failed, .cancelled:
                return await retry(existing.id)
            default:
                return .queued(existing.id)
            }
        }
        if await blockedByNetwork() {
            return .rejected(.cellularBlocked)
        }
        let machine = DownloadMachine()
        var mutable = machine
        let effects = mutable.reduce(.enqueued(DownloadRequest(track: track, quality: quality)))
        guard let created = mutable.item else { return .rejected(.unknown("download-create")) }
        machines[created.id] = mutable
        order.append(created.id)
        // 通知权限只在设置页开关打开时由 `DownloadNotificationCenter` 请求；入队不碰权限。
        await execute(effects, for: created.id)
        await pump()
        broadcast()
        return .queued(created.id)
    }

    public func confirm(_ id: DownloadID) async {
        guard machines[id] != nil else { return }
        let effects = reduce(id, .confirmationAccepted)
        await execute(effects, for: id)
    }

    public func decline(_ id: DownloadID) async {
        guard machines[id] != nil else { return }
        let effects = reduce(id, .confirmationDeclined)
        await execute(effects, for: id)
        removeRecord(id)
    }

    public func cancel(_ id: DownloadID) async {
        guard machines[id] != nil else { return }
        await transport.cancel(id)
        let effects = reduce(id, .cancelRequested)
        await execute(effects, for: id)
        removeRecord(id)
    }

    public func delete(_ id: DownloadID) async {
        guard let item = machines[id]?.item else { return }
        if let path = item.localPath {
            await files.remove(at: path)
        }
        if let fileName = item.fileName {
            await files.remove(at: LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName))
            await files.remove(at: LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName))
        }
        removeRecord(id)
    }

    public func retry(_ id: DownloadID) async -> DownloadEnqueueResult {
        guard machines[id]?.item != nil else { return .rejected(.fileMissing) }
        if await blockedByNetwork() { return .rejected(.cellularBlocked) }
        let effects = reduce(id, .retryRequested)
        await execute(effects, for: id)
        if machines[id]?.item?.status == .queued {
            await pump()
            broadcast()
            return .queued(id)
        }
        if let status = machines[id]?.item?.status, status.isActive {
            return .queued(id)
        }
        return .rejected(.unknown("download-retry"))
    }

    // MARK: - 查询

    public func items() async -> [DownloadItem] {
        await start()
        return itemsInternal()
    }

    public func changes() async -> AsyncStream<[DownloadItem]> {
        await start()
        let (stream, continuation) = AsyncStream<[DownloadItem]>.makeStream()
        let id = UUID()
        continuations[id] = continuation
        continuation.yield(itemsInternal())
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropContinuation(id) }
        }
        return stream
    }

    // MARK: - 状态机

    @discardableResult
    private func reduce(_ id: DownloadID, _ event: DownloadEvent) -> [DownloadEffect] {
        guard var machine = machines[id] else { return [] }
        let effects = machine.reduce(event)
        machines[id] = machine
        return effects
    }

    private func execute(_ effects: [DownloadEffect], for id: DownloadID) async {
        var needsBroadcast = false
        for effect in effects {
            switch effect {
            case .resolve:
                needsBroadcast = true
                Task { await self.runResolve(id) }
            case .startTransfer:
                needsBroadcast = true
                await startTransfer(id)
            case .verify:
                needsBroadcast = true
                Task { await self.runVerify(id) }
            case .persist:
                needsBroadcast = true
                await persistAll()
            case .removeFile:
                if let path = machines[id]?.item?.localPath {
                    await files.remove(at: path)
                }
            case .notifyCompleted:
                if let item = machines[id]?.item {
                    await notifier.completed(item)
                }
            case .logIgnored(let reason):
                diagnostics.record("download.illegal-transition \(reason) \(id)", level: .warning)
            }
        }
        await pumpIfNeeded()
        if needsBroadcast { broadcast() }
    }

    /// 队列推进：解析 + 传输最多 `maxConcurrentTransfers` 条同时跑。
    private func pump() async {
        var active = itemsInternal().filter {
            $0.status == .resolving || $0.status == .downloading || $0.status == .verifying
        }.count
        let queued = itemsInternal()
            .filter { $0.status == .queued }
            .sorted { lhs, rhs in
                let left = order.firstIndex(of: lhs.id) ?? order.count
                let right = order.firstIndex(of: rhs.id) ?? order.count
                return left < right
            }
        for item in queued {
            guard active < DownloadPolicies.maxConcurrentTransfers else { break }
            let effects = reduce(item.id, .startRequested)
            await execute(effects, for: item.id)
            active += 1
        }
    }

    private func pumpIfNeeded() async {
        let hasQueued = itemsInternal().contains { $0.status == .queued }
        guard hasQueued else { return }
        await pump()
    }

    // MARK: - 解析

    private func runResolve(_ id: DownloadID) async {
        guard let item = machines[id]?.item else { return }
        let deadline = Deadline.after(TimeBudget.downloadResolve)
        let target: PlaybackTarget
        switch await seeds.seed(for: item.track, before: deadline) {
        case .failure(let failure):
            diagnostics.record("download.seed-failed \(failure)", level: .warning)
            await execute(reduce(id, .resolveFailed(failure)), for: id)
            return
        case .success(let seed):
            // 展示身份原样进 target，解析结果只进 seed（FR-HOME-009）。
            target = PlaybackTarget(display: item.track, seed: seed)
        }
        let outcome = await streams.resolve(target, quality: item.requestedQuality, before: deadline)
        switch outcome {
        case .resolved(let audio):
            resolvedAudio[id] = audio
            await execute(reduce(id, .resolveSucceeded(audio)), for: id)
        case .failed(let failure):
            diagnostics.record("download.resolve-failed \(failure)", level: .warning)
            await execute(reduce(id, .resolveFailed(failure)), for: id)
        }
    }

    // MARK: - 传输

    private func startTransfer(_ id: DownloadID) async {
        guard var item = machines[id]?.item, item.status == .downloading else { return }
        guard let audio = resolvedAudio[id] else {
            await execute(reduce(id, .transferFailed(.noSource)), for: id)
            return
        }
        if audio.origin.isLocal {
            item.fileName = audio.url.lastPathComponent
            item.localPath = audio.url.path
            machines[id]?.item = item
            await execute(reduce(id, .transferCompleted(bytes: audio.facts.totalBytes)), for: id)
            return
        }
        let container = item.container ?? .unknown
        let fileName = DownloadFileNaming.fileName(for: item.track, container: container)
        let path = await files.destinationPath(for: fileName)
        item.fileName = fileName
        item.localPath = path
        machines[id]?.item = item
        lastProgress[id] = 0
        let transfer = DownloadTransfer(id: id, url: audio.url,
                                        headers: audio.headers,
                                        destinationPath: path)
        do {
            try await transport.start(transfer)
        } catch let failure as AppFailure {
            await execute(reduce(id, .transferFailed(failure)), for: id)
        } catch {
            await execute(reduce(id, .transferFailed(.unknown("download-start"))), for: id)
        }
    }

    var resolvedAudio: [DownloadID: ResolvedAudio] = [:]

    private func handleTransfer(_ event: DownloadTransferEvent) async {
        if shareMachines[event.downloadID] != nil { await handleShareTransfer(event); return }
        switch event {
        case .progress(let id, let progress):
            guard machines[id]?.item?.status == .downloading else { return }
            let previous = lastProgress[id] ?? 0
            let delta = progress.fraction - previous
            guard delta >= DownloadPolicies.progressStep || progress.isFinished else { return }
            lastProgress[id] = progress.fraction
            await execute(reduce(id, .progress(progress)), for: id)
        case .completed(let id, let path, let bytes):
            if var item = machines[id]?.item, item.localPath == nil {
                item.localPath = path
                machines[id]?.item = item
            }
            await execute(reduce(id, .transferCompleted(bytes: bytes)), for: id)
        case .failed(let id, let failure):
            diagnostics.record("download.transfer-failed \(failure)", level: .error)
            await execute(reduce(id, .transferFailed(failure)), for: id)
        }
    }

    // MARK: - 验真

    private func runVerify(_ id: DownloadID) async {
        guard let item = machines[id]?.item, let path = item.localPath else {
            await execute(reduce(id, .verifyFailed(.fileMissing)), for: id)
            return
        }
        guard let size = await files.size(at: path) else {
            await execute(reduce(id, .verifyFailed(.fileMissing)), for: id)
            return
        }
        let head = await files.head(at: path, bytes: DownloadPolicies.verifyHeadBytes)
        switch DownloadVerifier.evaluate(item: item, size: size, head: head) {
        case .rejected(let failure):
            diagnostics.record("download.rejected \(failure)", level: .warning)
            await execute(reduce(id, .verifyFailed(failure)), for: id)
        case .admitted:
            await execute(reduce(id, .verifyPassed), for: id)
        }
    }

    // MARK: - 落盘 / 广播

    func persistAll() async {
        await records.save(itemsInternal())
    }

    func itemsInternal() -> [DownloadItem] {
        order.compactMap { machines[$0]?.item }
    }

    func broadcast() {
        let snapshot = itemsInternal()
        for continuation in continuations.values {
            continuation.yield(snapshot)
        }
    }

    private func dropContinuation(_ id: UUID) {
        continuations[id] = nil
    }

    private func removeRecord(_ id: DownloadID) {
        machines[id] = nil
        order.removeAll { $0 == id }
        lastProgress[id] = nil
        resolvedAudio[id] = nil
        Task { await self.persistAll() }
        broadcast()
    }

    func blockedByNetwork() async -> Bool {
        guard await settings.wifiOnlyDownload() else { return false }
        return await network.isCellular()
    }
}

extension DownloadEngine {
    public func downloadedFile(for trackID: TrackID) async -> DownloadedFile? {
        await start()
        guard let item = itemsInternal().first(where: {
            $0.track.id == trackID && $0.status == .completed && !$0.fileMissing
        }), let path = item.localPath,
            let url = await files.url(for: path) else { return nil }
        let bytes = await files.size(at: path) ?? item.progress.receivedBytes
        return DownloadedFile(trackID: trackID, url: url,
                              fileName: item.fileName ?? url.lastPathComponent,
                              bytes: bytes,
                              quality: item.actualQuality ?? item.requestedQuality,
                              backend: item.backend,
                              container: item.container)
    }

    public func refreshFilePresence() async {
        for item in itemsInternal() where item.status == .completed {
            let exists = await files.exists(at: item.localPath ?? "")
            let effects = reduce(item.id, .filePresence(missing: !exists))
            await execute(effects, for: item.id)
        }
    }

    public func unresolved() async -> [DownloadItem] {
        DownloadListQuery.unresolved(await items())
    }

    public func unresolvedText() async -> String {
        DownloadListQuery.unresolvedText(await items())
    }

    public func saveLocation() async -> DownloadSaveLocation {
        await files.saveLocation()
    }

    public func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        try await files.setSaveLocation(url: url)
    }

    public func resetSaveLocation() async {
        await files.resetSaveLocation()
    }
}

// MARK: - 本地导入记录（M5-S3）

/// 导入的本地曲目也进这一份下载记录（列表唯一真值源；FR-LIB-001 要求出现在下载页），
/// 不另建列表文件。导入只借这条路写「一条已完成的本地文件记录」，不走状态机。
extension DownloadEngine: LocalRecordWriting {
    public func records() async -> [DownloadItem] {
        await items()
    }

    public func record(for id: TrackID) async -> DownloadItem? {
        await start()
        return itemsInternal().first { $0.track.id == id }
    }

    public func insertImported(_ drafts: [ImportedRecordDraft]) async -> [DownloadID] {
        await start()
        var ids: [DownloadID] = []
        for draft in drafts {
            let item = DownloadItem(
                track: draft.track,
                requestedQuality: .standard,
                container: draft.container,
                status: .completed,
                progress: DownloadProgress(receivedBytes: draft.bytes,
                                           expectedBytes: draft.bytes),
                fileName: draft.fileName,
                localPath: draft.localPath,
                createdAt: Date(),
                finishedAt: Date(),
                origin: .localFile,
                trackMeta: draft.meta ?? TrackMeta(source: "local-import"),
                fileFacts: draft.facts
            )
            machines[item.id] = DownloadMachine(item: item)
            order.append(item.id)
            ids.append(item.id)
        }
        await persistAll()
        broadcast()
        return ids
    }

    public func updateTrack(_ id: TrackID, track: DisplayedTrack) async {
        await start()
        guard let target = itemsInternal().first(where: { $0.track.id == id }),
              var machine = machines[target.id], var item = machine.item else { return }
        item.track = track
        machine.item = item
        machines[target.id] = machine
        await persistAll()
        broadcast()
    }

    public func updateLocalState(_ id: TrackID, meta: TrackMeta?, facts: LocalFileFacts?) async {
        await start()
        guard let target = itemsInternal().first(where: { $0.track.id == id }),
              var machine = machines[target.id], var item = machine.item else { return }
        if let meta { item.trackMeta = meta }
        if let facts { item.fileFacts = facts }
        machine.item = item
        machines[target.id] = machine
        await persistAll()
        broadcast()
    }
}
