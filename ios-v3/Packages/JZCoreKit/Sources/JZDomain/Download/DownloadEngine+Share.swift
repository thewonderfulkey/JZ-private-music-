import Foundation
import JZCore

/// T106/T108：分享临时下载。复用同一个 DownloadMachine（T108：自动接受最高可得档，不询问）、
/// DownloadVerifier、transport、取流与 `DownloadFilePort.shareTempPath`；
/// 状态独立（不写 records、不进下载列表/通知/未解决清单）。
extension DownloadEngine: ShareSongServing {
    public func downloadedFileForShare(for trackID: TrackID) async -> DownloadedFile? {
        await downloadedFile(for: trackID)
    }

    public func shareItems() async -> [DownloadItem] {
        await start()
        return shareItemsInternal()
    }

    public func shareChanges() async -> AsyncStream<[DownloadItem]> {
        await start()
        let (stream, continuation) = AsyncStream<[DownloadItem]>.makeStream()
        let id = UUID()
        shareContinuations[id] = continuation
        continuation.yield(shareItemsInternal())
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropShareContinuation(id) }
        }
        return stream
    }

    public func beginShareDownload(_ track: DisplayedTrack) async -> ShareDownloadStart {
        await start()
        // T108：已下载（任意档位）直接用，不删；不再比较档位/回选择。
        if let existing = await downloadedFile(for: track.id) {
            return .useExisting(existing)
        }
        // T118：「仅 Wi-Fi 下载」的拦截移到 `runShareResolve`——先看本地/播放缓存（不触网），
        // 命中即可直接分享；真正需要联网取流时才拦（否则与面板「正在播放（已缓存）直接分享」矛盾）。
        let active = shareOrder.filter {
            shareMachines[$0]?.item?.track.id == track.id
                && shareMachines[$0]?.item?.status.isActive == true
        }
        for id in active { await cancelShareDownload(id) }

        let machine = DownloadMachine()
        var mutable = machine
        // T108：取流走播放口径（不按档位），这里只给状态机一个与播放默认档一致的比较值；
        // 实际档位较低时由 runShareResolve 自动接受（不询问）。
        _ = mutable.reduce(.enqueued(DownloadRequest(track: track,
                                                     quality: StreamPolicies.playbackQuality)))
        guard let created = mutable.item else {
            return .rejected(.unknown("share-download-create"))
        }
        shareMachines[created.id] = mutable
        shareOrder.append(created.id)
        let effects = reduceShare(created.id, .startRequested)
        await executeShare(effects, for: created.id)
        return .started(created.id)
    }

    public func cancelShareDownload(_ id: DownloadID) async {
        guard let item = shareMachines[id]?.item else { return }
        if item.status.isActive {
            await transport.cancel(id)
            let effects = reduceShare(id, .cancelRequested)
            await executeShare(effects, for: id)
        }
        await removeShareTempIfNeeded(id: id)
        removeShareRecord(id)
    }

    public func finishShareDownload(_ id: DownloadID) async {
        guard let item = shareMachines[id]?.item else { return }
        if item.status.isActive {
            await transport.cancel(id)
            let effects = reduceShare(id, .cancelRequested)
            await executeShare(effects, for: id)
        }
        await removeShareTempIfNeeded(id: id)
        removeShareRecord(id)
    }

    public func shareFileURL(for id: DownloadID) async -> URL? {
        guard let path = shareMachines[id]?.item?.localPath else { return nil }
        return await files.url(for: path)
    }

    // MARK: - 状态机执行（与主下载同构；persist/notify 直接忽略）

    @discardableResult
    func reduceShare(_ id: DownloadID, _ event: DownloadEvent) -> [DownloadEffect] {
        guard var machine = shareMachines[id] else { return [] }
        let effects = machine.reduce(event)
        shareMachines[id] = machine
        return effects
    }

    func handleShareTransfer(_ event: DownloadTransferEvent) async {
        switch event {
        case .progress(let id, let progress):
            guard shareMachines[id]?.item?.status == .downloading else { return }
            let previous = lastProgress[id] ?? 0
            let delta = progress.fraction - previous
            guard delta >= DownloadPolicies.progressStep || progress.isFinished else { return }
            lastProgress[id] = progress.fraction
            await executeShare(reduceShare(id, .progress(progress)), for: id)
        case .completed(let id, let path, let bytes):
            if var item = shareMachines[id]?.item, item.localPath == nil {
                item.localPath = path
                shareMachines[id]?.item = item
            }
            await executeShare(reduceShare(id, .transferCompleted(bytes: bytes)), for: id)
        case .failed(let id, let failure):
            diagnostics.record("share-download.transfer-failed \(failure)", level: .error)
            await executeShare(reduceShare(id, .transferFailed(failure)), for: id)
        }
    }

    private func executeShare(_ effects: [DownloadEffect], for id: DownloadID) async {
        for effect in effects {
            switch effect {
            case .resolve:
                broadcastShare()
                Task { await self.runShareResolve(id) }
            case .startTransfer:
                broadcastShare()
                await startShareTransfer(id)
            case .verify:
                broadcastShare()
                Task { await self.runShareVerify(id) }
            case .persist:
                break
            case .removeFile:
                await removeShareTempIfNeeded(id: id)
            case .notifyCompleted:
                break
            case .logIgnored(let reason):
                diagnostics.record("share-download.illegal-transition \(reason) \(id)",
                                   level: .warning)
            }
        }
        broadcastShare()
    }

    // MARK: - 解析 / 传输 / 验真（复用唯一取流/传输/验真）

    private func runShareResolve(_ id: DownloadID) async {
        guard let item = shareMachines[id]?.item else { return }
        // T108：与播放同一条取流口径与同一时间预算——本地文件/播放缓存优先（当前播放的直接命中，
        // 不重新取流），否则本平台先到先用、再跨平台先到先用；不召回全部源按音质排序。
        let deadline = Deadline.after(TimeBudget.firstAudio)
        let target: PlaybackTarget
        switch await seeds.seed(for: item.track, before: deadline) {
        case .failure(let failure):
            diagnostics.record("share-download.seed-failed \(failure)", level: .warning)
            await executeShare(reduceShare(id, .resolveFailed(failure)), for: id)
            return
        case .success(let seed):
            target = PlaybackTarget(display: item.track, seed: seed)
        }
        // T118：先只看本地文件/播放缓存（不触网）——已下载/正在播放（已缓存）的不受 Wi-Fi-only+蜂窝影响。
        if let cached = await streams.resolveLocalOrCached(target) {
            switch cached {
            case .resolved(let audio):
                diagnostics.record("share-download.local-or-cached", level: .info)
                await acceptShareResolved(id, audio: audio)
            case .failed(let failure):
                diagnostics.record("share-download.local-or-cached-failed \(failure)",
                                   level: .warning)
                await executeShare(reduceShare(id, .resolveFailed(failure)), for: id)
            }
            return
        }
        if await blockedByNetwork() {
            diagnostics.record("share-download.cellular-blocked", level: .warning)
            await executeShare(reduceShare(id, .resolveFailed(.cellularBlocked)), for: id)
            return
        }
        let outcome = await streams.resolve(target, intent: .userTap, before: deadline)
        switch outcome {
        case .resolved(let audio):
            await acceptShareResolved(id, audio: audio)
        case .failed(let failure):
            diagnostics.record("share-download.resolve-failed \(failure)", level: .warning)
            await executeShare(reduceShare(id, .resolveFailed(failure)), for: id)
        }
    }

    /// T108：解析成功（含 T118 的本地/缓存直取）统一落状态：自动接受实际档位（不弹低档确认）。
    private func acceptShareResolved(_ id: DownloadID, audio: ResolvedAudio) async {
        resolvedAudio[id] = audio
        let effects = reduceShare(id, .resolveSucceeded(audio))
        if shareMachines[id]?.item?.status == .awaitingConfirmation {
            // 分享永远自动接受最高可得档（包括低于 128K 的实测源），不弹低档确认。
            let requested = shareMachines[id]?.item?.requestedQuality.rawValue ?? "?"
            let actual = shareMachines[id]?.item?.actualQuality?.rawValue ?? "?"
            diagnostics.record("share-download.auto-lower \(requested)->\(actual)",
                               level: .info)
            await executeShare(reduceShare(id, .confirmationAccepted), for: id)
        } else {
            await executeShare(effects, for: id)
        }
    }

    private func startShareTransfer(_ id: DownloadID) async {
        guard var item = shareMachines[id]?.item, item.status == .downloading else { return }
        guard let audio = resolvedAudio[id] else {
            await executeShare(reduceShare(id, .transferFailed(.noSource)), for: id)
            return
        }
        if audio.origin == .localFile {
            // 用户本地文件（已下载）：直接分享、绝不改写、绝不删除。
            item.fileName = audio.url.lastPathComponent
            item.localPath = audio.url.path
            shareMachines[id]?.item = item
            await executeShare(reduceShare(id, .transferCompleted(bytes: audio.facts.totalBytes)),
                               for: id)
            return
        }
        let container = item.container ?? .unknown
        let fileName = DownloadFileNaming.fileName(for: item.track, container: container)
        let path = await files.shareTempPath(for: id, fileName: fileName)
        item.fileName = fileName
        item.localPath = path
        shareMachines[id]?.item = item
        if audio.origin == .playbackCache {
            // T108：当前播放/缓存命中的音频直接复制到分享临时目录（不重新取流），
            // 之后只对临时副本内嵌信息、分享完删副本；播放缓存原件不动。
            let copied = await files.copyIntoShareTemp(from: audio.url, to: path)
            guard copied else {
                diagnostics.record("share-download.cache-copy-failed", level: .warning)
                await executeShare(reduceShare(id, .transferFailed(.fileMissing)), for: id)
                return
            }
            await executeShare(reduceShare(id, .transferCompleted(bytes: audio.facts.totalBytes)),
                               for: id)
            return
        }
        lastProgress[id] = 0
        let transfer = DownloadTransfer(id: id, url: audio.url, headers: audio.headers,
                                        destinationPath: path)
        do {
            try await transport.start(transfer)
        } catch let failure as AppFailure {
            await executeShare(reduceShare(id, .transferFailed(failure)), for: id)
        } catch {
            await executeShare(reduceShare(id, .transferFailed(.unknown("share-download-start"))),
                               for: id)
        }
    }

    private func runShareVerify(_ id: DownloadID) async {
        guard let item = shareMachines[id]?.item, let path = item.localPath else {
            await executeShare(reduceShare(id, .verifyFailed(.fileMissing)), for: id)
            return
        }
        guard let size = await files.size(at: path) else {
            await executeShare(reduceShare(id, .verifyFailed(.fileMissing)), for: id)
            return
        }
        let head = await files.head(at: path, bytes: DownloadPolicies.verifyHeadBytes)
        switch DownloadVerifier.evaluate(item: item, size: size, head: head) {
        case .rejected(let failure):
            diagnostics.record("share-download.rejected \(failure)", level: .warning)
            await executeShare(reduceShare(id, .verifyFailed(failure)), for: id)
        case .admitted:
            await executeShare(reduceShare(id, .verifyPassed), for: id)
        }
    }

    // MARK: - 清理与广播

    private func removeShareTempIfNeeded(id: DownloadID) async {
        guard let item = shareMachines[id]?.item, let path = item.localPath else { return }
        // 只有用户本地文件（已下载）不删；播放缓存被复制到 JZShare 的临时副本要清理
        // （removeShareTemp 自身还会拒绝临时根之外的路径，双保险）。
        if item.origin == .localFile { return }
        let removed = await files.removeShareTemp(at: path)
        if !removed {
            diagnostics.record("share-download.temp-remove-skipped", level: .info)
        }
    }

    private func removeShareRecord(_ id: DownloadID) {
        shareMachines[id] = nil
        shareOrder.removeAll { $0 == id }
        lastProgress[id] = nil
        resolvedAudio[id] = nil
        broadcastShare()
    }

    func shareItemsInternal() -> [DownloadItem] {
        shareOrder.compactMap { shareMachines[$0]?.item }
    }

    func broadcastShare() {
        let snapshot = shareItemsInternal()
        for continuation in shareContinuations.values {
            continuation.yield(snapshot)
        }
    }

    private func dropShareContinuation(_ id: UUID) {
        shareContinuations[id] = nil
    }
}

extension DownloadTransferEvent {
    var downloadID: DownloadID {
        switch self {
        case .progress(let id, _), .completed(let id, _, _), .failed(let id, _):
            return id
        }
    }
}
