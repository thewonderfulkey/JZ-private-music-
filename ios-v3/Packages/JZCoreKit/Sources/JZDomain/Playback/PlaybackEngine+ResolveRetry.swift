import Foundation
import JZCore

/// T87/T91：解析完成与解析阶段瞬态自动重试（从 PlaybackEngine 拆出满足 G06）。
/// 对用户主动点播与自动下一首、尚未 resolved、仍在 resolving 的当前曲做有界重试；
/// 403/429/离线/取消/身份拒绝不重试（红线）；心动接续仍走原有跳歌口径。
extension PlaybackEngine {
    func completeResolve(_ result: StreamResolution, generation: UInt64) async {
        let trackKey = state.currentTrackID?.key ?? "-"
        switch result {
        case .resolved(let audio):
            diagnostics.record("playback.resolve.ok track=\(trackKey) generation=\(generation)"
                               + " backend=\(audio.backend.rawValue) origin=\(audio.origin.rawValue)",
                               level: .info)
            await send(.resolveSucceeded(generation, audio))
        case .failed(let failure):
            diagnostics.record("playback.resolve.fail track=\(trackKey) generation=\(generation)"
                               + " reason=\(AppFailureCode.encode(failure))", level: .warning)
            // T87：解析阶段瞬态失败（noSource/timeout 等）先在引擎内自动重试同一首，不先弹“重试”页。
            if shouldRetryResolve(failure, generation: generation) {
                resolveRetriesUsed += 1
                diagnostics.record("playback.resolve.retry track=\(trackKey)"
                                   + " generation=\(generation) attempt=\(resolveRetriesUsed)"
                                   + " reason=\(AppFailureCode.encode(failure))",
                                   level: .info)
                scheduleResolveRetry(generation: generation)
                return
            }
            await send(.resolveFailed(generation, failure))
        }
    }

    /// 只对「用户主动点播 / 自动下一首的当前曲 / 还没 resolved / 仍在 resolving」做有界自动重试；
    /// 离线走网络恢复、心动接续走 fail 的跳歌口径，这里不重复介入。
    private func shouldRetryResolve(_ failure: AppFailure, generation: UInt64) -> Bool {
        let retryableIntent = state.startIntent == .userTap || state.startIntent == .autoNext
        guard state.generation == generation,
              state.phase == .resolving,
              state.resolved == nil,
              retryableIntent,
              resolveRetriesUsed < PlaybackPolicies.maxResolveRetries else { return false }
        return PlaybackPolicies.isResolveRetryable(failure)
    }

    private func scheduleResolveRetry(generation: UInt64) {
        resolveRetryTask?.cancel()
        resolveRetryTask = Task { [weak self] in
            do {
                try await ContinuousClock().sleep(for: PlaybackPolicies.resolveRetryDelay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.performResolveRetry(generation: generation)
        }
    }

    private func performResolveRetry(generation: UInt64) async {
        guard state.generation == generation,
              state.phase == .resolving,
              state.resolved == nil else { return }
        beginResolve(index: state.index, deadline: Deadline.after(TimeBudget.firstAudio),
                     generation: generation, fromRetry: true)
    }

    /// 队列当前下标对应的展示行（从主文件拆出满足 G06）。
    func display(at index: Int) -> DisplayedTrack? {
        guard let queue = state.queue, index >= 0, index < queue.count else { return nil }
        return queue.items[index]
    }
}
