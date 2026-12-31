import Foundation
import JZCore

/// T106：分享临时下载。复用同一个 DownloadMachine（降档确认）、DownloadVerifier、transport、取流与
/// `DownloadFilePort.shareTempPath`；状态独立（不写 records、不进下载列表/通知/未解决清单）。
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

    public func beginShareDownload(_ track: DisplayedTrack,
                                   quality: QualityTier) async -> ShareDownloadStart {
        await start()
        if let existing = await downloadedFile(for: track.id) {
            if existing.quality == quality { return .useExisting(existing) }
            return .qualityMismatch(downloaded: existing.quality)
        }
        if await blockedByNetwork() { return .rejected(.cellularBlocked) }
        let active = shareOrder.filter {
            shareMachines[$0]?.item?.track.id == track.id
                && shareMachines[$0]?.item?.status.isActive == true
        }
        for id in active { await cancelShareDownload(id) }

        let machine = DownloadMachine()
        var mutable = machine
        _ = mutable.reduce(.enqueued(DownloadRequest(track: track, quality: quality)))
        guard let created = mutable.item else {
            return .rejected(.unknown("share-download-create"))
        }
        shareMachines[created.id] = mutable
        shareOrder.append(created.id)
        let effects = reduceShare(created.id, .startRequested)
        await executeShare(effects, for: created.id)
        return .started(created.id)
    }

    public func confirmShareDownload(_ id: DownloadID) async {
        guard shareMachines[id] != nil else { return }
        let effects = reduceShare(id, .confirmationAccepted)
        await executeShare(effects, for: id)
    }

    public func declineShareDownload(_ id: DownloadID) async {
        guard shareMachines[id] != nil else { return }
        let effects = reduceShare(id, .confirmationDeclined)
        await executeShare(effects, for: id)
        await removeShareTempIfNeeded(id: id)
        removeShareRecord(id)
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
        let deadline = Deadline.after(TimeBudget.downloadResolve)
        let target: PlaybackTarget
        switch await seeds.seed(for: item.track, before: deadline) {
        case .failure(let failure):
            diagnostics.record("share-download.seed-failed \(failure)", level: .warning)
            await executeShare(reduceShare(id, .resolveFailed(failure)), for: id)
            return
        case .success(let seed):
            target = PlaybackTarget(display: item.track, seed: seed)
        }
        let outcome = await streams.resolve(target, quality: item.requestedQuality, before: deadline)
        switch outcome {
        case .resolved(let audio):
            resolvedAudio[id] = audio
            await executeShare(reduceShare(id, .resolveSucceeded(audio)), for: id)
        case .failed(let failure):
            diagnostics.record("share-download.resolve-failed \(failure)", level: .warning)
            await executeShare(reduceShare(id, .resolveFailed(failure)), for: id)
        }
    }

    private func startShareTransfer(_ id: DownloadID) async {
        guard var item = shareMachines[id]?.item, item.status == .downloading else { return }
        guard let audio = resolvedAudio[id] else {
            await executeShare(reduceShare(id, .transferFailed(.noSource)), for: id)
            return
        }
        if audio.origin.isLocal {
            // 本地 origin（下载/缓存命中）只能分享：绝不落临时路径、绝不进入删除路径。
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
        if item.origin?.isLocal == true { return }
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
