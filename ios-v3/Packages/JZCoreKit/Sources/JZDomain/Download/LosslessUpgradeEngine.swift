import Foundation
import JZCore

/// T76 无损升级批次（手动触发、逐首串行）：
/// 解析复用唯一 `QualityStreamServing`（含身份闸/跨平台补源），下载复用唯一传输与文件端口，
/// 验真复用 `DownloadVerifier` + 文件头嗅探，成功后经 `LosslessUpgradeApplying` 交换记录。
/// 拿不到真无损或任何失败都保留原文件；只清理本次新下载的残留。
public actor LosslessUpgradeEngine: LosslessUpgradeServing {
    private enum OneOutcome {
        case upgraded
        case noLossless
        case failed(AppFailure, halt: Bool)
        case stopped
    }

    private enum TransferResult {
        case completed(Int64)
        case failed(AppFailure)
    }

    /// 单次传输的等待点：传输事件与用户停止谁先到谁先完成，只完成一次。
    private actor TransferWaiter {
        private var continuation: CheckedContinuation<TransferResult, Never>?
        private var result: TransferResult?

        func wait() async -> TransferResult {
            if let result { return result }
            return await withCheckedContinuation { continuation = $0 }
        }

        func finish(_ value: TransferResult) {
            guard result == nil else { return }
            result = value
            if let continuation {
                self.continuation = nil
                continuation.resume(returning: value)
            }
        }
    }

    private let applier: any LosslessUpgradeApplying
    private let streams: any QualityStreamServing
    private let seeds: any TrackSeedProviding
    private let transport: any DownloadTransporting
    private let files: any DownloadFilePort
    private let network: any DownloadNetworkPort
    private let settings: any DownloadSettingsPort
    private let diagnostics: any DiagnosticsPort

    private var running = false
    private var stopped = false
    private var currentTransfer: DownloadID?
    private var transferWaiters: [DownloadID: TransferWaiter] = [:]
    private var eventTask: Task<Void, Never>?
    private var progressContinuations: [UUID: AsyncStream<LosslessUpgradeProgress>.Continuation] = [:]

    public init(applier: any LosslessUpgradeApplying,
                streams: any QualityStreamServing,
                seeds: any TrackSeedProviding,
                transport: any DownloadTransporting,
                files: any DownloadFilePort,
                network: any DownloadNetworkPort,
                settings: any DownloadSettingsPort,
                diagnostics: any DiagnosticsPort) {
        self.applier = applier
        self.streams = streams
        self.seeds = seeds
        self.transport = transport
        self.files = files
        self.network = network
        self.settings = settings
        self.diagnostics = diagnostics
    }

    // MARK: - 查询 / 进度

    public func losslessUpgradeCandidates() async -> [DownloadItem] {
        await applier.losslessUpgradeCandidates()
    }

    public func losslessUpgradeProgress() async -> AsyncStream<LosslessUpgradeProgress> {
        let (stream, continuation) = AsyncStream<LosslessUpgradeProgress>.makeStream()
        let id = UUID()
        progressContinuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropProgress(id) }
        }
        return stream
    }

    private func dropProgress(_ id: UUID) {
        progressContinuations[id] = nil
    }

    private func broadcast(_ progress: LosslessUpgradeProgress) {
        for continuation in progressContinuations.values {
            continuation.yield(progress)
        }
    }

    // MARK: - 批次

    public func losslessUpgrade(_ trackIDs: [TrackID]) async -> LosslessUpgradeReport {
        guard !running else {
            diagnostics.record("lossless-upgrade.busy", level: .info)
            return LosslessUpgradeReport()
        }
        running = true
        stopped = false
        defer {
            running = false
            currentTransfer = nil
        }
        var candidates = await applier.losslessUpgradeCandidates()
        if !trackIDs.isEmpty {
            let wanted = Set(trackIDs.map(\.key))
            candidates = candidates.filter { wanted.contains($0.track.id.key) }
        }
        let total = candidates.count
        guard total > 0 else { return LosslessUpgradeReport() }
        if await settings.wifiOnlyDownload(), await network.isCellular() {
            return LosslessUpgradeReport(blocked: .cellularBlocked)
        }
        var report = LosslessUpgradeReport()
        broadcast(LosslessUpgradeProgress(finished: 0, total: total, currentTitle: ""))
        batch: for (index, item) in candidates.enumerated() {
            if stopped {
                report.stopped = true
                break batch
            }
            broadcast(LosslessUpgradeProgress(finished: index, total: total,
                                              currentTitle: item.track.title))
            switch await upgradeOne(item) {
            case .upgraded:
                report.upgraded.append(item.track.id)
                broadcast(LosslessUpgradeProgress(finished: index + 1, total: total,
                                                  currentTitle: item.track.title))
            case .noLossless:
                report.keptNoLossless.append(
                    LosslessUpgradeKept(trackID: item.track.id, title: item.track.title))
                diagnostics.record("lossless-upgrade.kept-no-lossless \(item.track.id.key)",
                                   level: .info)
                broadcast(LosslessUpgradeProgress(finished: index + 1, total: total,
                                                  currentTitle: item.track.title))
            case .failed(let failure, let halt):
                report.failed.append(LosslessUpgradeFailure(
                    trackID: item.track.id, title: item.track.title, failure: failure))
                diagnostics.record("lossless-upgrade.failed \(item.track.id.key) \(failure)",
                                   level: .warning)
                broadcast(LosslessUpgradeProgress(finished: index + 1, total: total,
                                                  currentTitle: item.track.title,
                                                  stopped: halt))
                if halt {
                    report.stopped = true
                    break batch
                }
            case .stopped:
                report.stopped = true
                broadcast(LosslessUpgradeProgress(finished: index, total: total,
                                                  currentTitle: item.track.title, stopped: true))
                break batch
            }
        }
        return report
    }

    public func stopLosslessUpgrade() async {
        stopped = true
        if let id = currentTransfer {
            await transport.cancel(id)
            if let waiter = transferWaiters.removeValue(forKey: id) {
                await waiter.finish(.failed(.cancelled))
            }
        }
    }

    // MARK: - 传输事件（唯一订阅，事件按 DownloadID 派给等待点；用户取消不依赖系统回事件）

    private func ensureSubscribed() async {
        guard eventTask == nil else { return }
        let events = await transport.events()
        eventTask = Task { [weak self] in
            for await event in events {
                await self?.handle(event)
            }
        }
    }

    private func handle(_ event: DownloadTransferEvent) async {
        switch event {
        case .completed(let id, _, let bytes):
            if let waiter = transferWaiters.removeValue(forKey: id) {
                await waiter.finish(.completed(bytes))
            }
        case .failed(let id, let failure):
            if let waiter = transferWaiters.removeValue(forKey: id) {
                await waiter.finish(.failed(failure))
            }
        case .progress:
            break
        }
    }

    // MARK: - 单首

    private func upgradeOne(_ item: DownloadItem) async -> OneOutcome {
        let deadline = Deadline.after(TimeBudget.downloadResolve)
        let seed: TrackSeed
        switch await seeds.seed(for: item.track, before: deadline) {
        case .failure(let failure):
            return failureOutcome(failure)
        case .success(let value):
            seed = value
        }
        let target = PlaybackTarget(display: item.track, seed: seed)
        switch await streams.resolve(target, quality: .lossless, before: deadline) {
        case .failed(let failure):
            diagnostics.record("lossless-upgrade.resolve-failed \(item.track.id.key) \(failure)",
                               level: .info)
            return failureOutcome(failure)
        case .resolved(let audio):
            guard LosslessUpgradeRules.isUsableLossless(audio) else {
                return .noLossless
            }
            return await downloadAndSwap(audio, for: item)
        }
    }

    private func failureOutcome(_ failure: AppFailure) -> OneOutcome {
        if case .cancelled = failure { return .stopped }
        if LosslessUpgradeRules.keepsWithoutLossless(failure) { return .noLossless }
        return .failed(failure, halt: LosslessUpgradeRules.haltsBatch(failure))
    }

    private func downloadAndSwap(_ audio: ResolvedAudio, for item: DownloadItem) async -> OneOutcome {
        let container = audio.facts.container
        let fileName = DownloadFileNaming.fileName(for: item.track, container: container)
        let path = await files.destinationPath(for: fileName)
        if path == item.localPath {
            return .failed(.unknown("lossless-upgrade-same-path"), halt: false)
        }
        if await files.exists(at: path) {
            return .failed(.unknown("lossless-upgrade-destination-exists"), halt: false)
        }
        let transferID = DownloadID()
        await ensureSubscribed()
        let waiter = TransferWaiter()
        transferWaiters[transferID] = waiter
        currentTransfer = transferID
        do {
            try await transport.start(DownloadTransfer(id: transferID, url: audio.url,
                                                       headers: audio.headers,
                                                       destinationPath: path))
        } catch let failure as AppFailure {
            transferWaiters.removeValue(forKey: transferID)
            currentTransfer = nil
            return failureOutcome(failure)
        } catch {
            transferWaiters.removeValue(forKey: transferID)
            currentTransfer = nil
            return .failed(.unknown("lossless-upgrade-start"), halt: false)
        }
        if stopped {
            transferWaiters.removeValue(forKey: transferID)
            currentTransfer = nil
            await transport.cancel(transferID)
            await files.remove(at: path)
            return .stopped
        }
        let result = await waiter.wait()
        transferWaiters.removeValue(forKey: transferID)
        currentTransfer = nil
        if stopped {
            await files.remove(at: path)
            return .stopped
        }
        if case .failed(let failure) = result {
            await files.remove(at: path)
            return failureOutcome(failure)
        }
        guard case .completed = result else {
            await files.remove(at: path)
            return .failed(.interrupted, halt: false)
        }
        let size = await files.size(at: path) ?? 0
        let head = await files.head(at: path, bytes: DownloadPolicies.verifyHeadBytes)
        guard let verified = LosslessUpgradeRules.verifiedContainer(head: head) else {
            await files.remove(at: path)
            return .failed(.verifyFailed, halt: false)
        }
        let probe = DownloadItem(track: item.track, requestedQuality: .lossless,
                                 backend: audio.backend, container: container,
                                 status: .verifying,
                                 progress: DownloadProgress(receivedBytes: 0,
                                                            expectedBytes: audio.facts.totalBytes),
                                 fileName: fileName, localPath: path)
        if case .rejected(let verifyFailure) = DownloadVerifier.evaluate(
            item: probe, size: size, head: head) {
            await files.remove(at: path)
            return .failed(verifyFailure, halt: false)
        }
        let replacement = LosslessUpgradeReplacement(
            trackID: item.track.id, fileName: fileName, localPath: path,
            receivedBytes: size, expectedBytes: audio.facts.totalBytes,
            container: verified, backend: audio.backend)
        guard await applier.applyLosslessUpgrade(replacement) else {
            await files.remove(at: path)
            return .failed(.unknown("lossless-upgrade-apply"), halt: false)
        }
        diagnostics.record("lossless-upgrade.done \(item.track.id.key)"
                           + " container=\(verified.rawValue) bytes=\(size)"
                           + " backend=\(audio.backend.rawValue)", level: .info)
        return .upgraded
    }
}
