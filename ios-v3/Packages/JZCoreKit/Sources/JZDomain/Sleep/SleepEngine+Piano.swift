import Foundation
import JZCore

// MARK: - T80 助眠钢琴层（在线公开歌单；与白噪音共用一套混音/音量/定时淡出）

extension SleepEngine {
    // MARK: 投影

    var pianoState: SleepPianoState {
        let layerPhase: SleepPianoPhase
        if !pianoActive {
            // 与白噪音一致：用户关掉后立即从 UI 消失（声音仍由包络淡出 0.5s）。
            layerPhase = .idle
        } else if pianoPreparing {
            layerPhase = .preparing
        } else if pianoSounding {
            layerPhase = .playing
        } else {
            layerPhase = .paused
        }
        let total = pianoQueue?.tracks.count ?? pianoCatalogSnapshot.tracks.count
        let position = pianoQueue.map { min($0.position + 1, $0.order.count) } ?? 0
        return SleepPianoState(
            phase: layerPhase,
            level: pianoLevel,
            current: pianoCurrent.map(Self.trackInfo),
            next: pianoQueue?.next.map(Self.trackInfo),
            position: position,
            total: total,
            mode: pianoMode,
            hasPlaylist: !pianoCatalogSnapshot.tracks.isEmpty
        )
    }

    private static func trackInfo(_ track: Track) -> SleepPianoTrackInfo {
        SleepPianoTrackInfo(title: track.name, artist: track.singer)
    }

    /// 钢琴层生效音量：与白噪音同一套 `SleepMixRule` 公式（等响度 trim 把钢琴也算一层）。
    func effectivePianoVolume() -> Float {
        SleepMixRule.effectiveVolume(level: pianoLevel, envelope: pianoEnvelope,
                                     master: master, activeCount: activeLayerCount)
    }

    // MARK: 对外命令

    /// 开关钢琴层：定时保留态点一下 = 恢复保留混音（与现有层一致）；否则关/开。
    public func togglePiano() async {
        if phase == .retainedAfterTimer {
            note("sleep.piano:toggle:resume")
            await resumePlayback()
            return
        }
        if pianoActive {
            await turnOffPiano()
            return
        }
        await startPianoLayer()
    }

    public func setPianoLevel(_ volume: Float) async {
        pianoLevel = SleepMixRule.clampLevel(volume)
        if pianoLive { await applyVolumes() }
        publishSnapshot()
    }

    /// 下一首（手动跳过；与播完自动前进同一条路径：列表循环，末尾回到开头）。
    public func pianoSkip() async {
        guard pianoActive else { return }
        await advancePiano(manual: true)
    }

    /// 换一批（只在本地快照池内轮换：按当前队列顺序跳到下一批开头；不联网刷新歌单）。
    public func pianoNextBatch() async {
        guard pianoActive, let queue = pianoQueue, queue.tracks.count > 1 else { return }
        await movePiano("next-batch", stopIfUnmoved: false) {
            $0.nextBatch(size: SleepPianoPolicies.batchSize)
        }
    }

    /// 顺序/随机切换：当前曲保持，其余重排（不立即重复当前曲）。
    public func setPianoMode(_ mode: SleepPianoMode) async {
        pianoMode = mode
        if var queue = pianoQueue {
            queue.setMode(mode, seed: pianoShuffleSeed())
            pianoQueue = queue
        }
        note("sleep.piano:mode:\(mode.rawValue)")
        publishSnapshot()
    }

    // MARK: 开层 / 取流 / 播放

    func startPianoLayer() async {
        guard pianoCatalog != nil, pianoStreams != nil, pianoPlayer != nil else {
            setNotice(kind: .sourceUnavailable, message: FailureCopy.sleepPianoSourceUnavailable)
            publishSnapshot()
            return
        }
        if phase == .paused {
            await resumePlayback()
        }
        if timer.isFading {
            cancelFadeForUserAction()
        }
        note("sleep.piano:toggle:on")
        pianoActive = true
        pianoPreparing = true
        pianoToken &+= 1
        let token = pianoToken
        phase = derivePhase()
        publishSnapshot()

        await arbiter.acquire(.sleep)
        guard pianoActive, pianoToken == token else {
            if !hasAnyActive && !hasAnyLive && !hasAnyPreparing {
                if await arbiter.currentOwner() == .sleep { await arbiter.release(.sleep) }
                await nowPlaying.clear()
                if phase != .idle { phase = .idle }
                publishSnapshot()
            }
            return
        }
        pausedByInterruption = false
        playbackHeld = false
        await preparePianoCurrent(resume: false)
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    /// 取当前曲流并播放（唯一 `StreamEngine` + 唯一 `SleepPianoPlayerPort`）。
    /// 歌单：先读本地快照；没有才按 TTL 刷新（刷新失败保留旧快照；空则提示）。
    func preparePianoCurrent(resume: Bool) async {
        guard pianoActive, let catalog = pianoCatalog,
              let streams = pianoStreams, let player = pianoPlayer else { return }
        let token = pianoToken
        pianoPreparing = true
        publishSnapshot()

        var snapshot = await catalog.load()
        if snapshot.tracks.isEmpty {
            snapshot = await catalog.refreshIfNeeded(now: clock())
        }
        guard pianoActive, pianoToken == token else { return }
        pianoCatalogSnapshot = snapshot
        guard !snapshot.tracks.isEmpty else {
            await failPiano(.unknown("sleep-piano-empty"))
            return
        }

        // 队列只在首次建；TTL 刷新不打断正在播放的队列。
        if pianoQueue == nil {
            pianoQueue = SleepPianoQueue(tracks: snapshot.tracks, mode: pianoMode,
                                         seed: pianoShuffleSeed())
        }
        guard let queue = pianoQueue, let track = queue.current else {
            await failPiano(.unknown("sleep-piano-empty"))
            return
        }

        pianoCurrent = track
        let audio: ResolvedAudio
        if let prefetched = pianoPrefetchedAudio, pianoPrefetchedTrackID == track.id {
            // 预取命中：自动前进不重复 resolve（也避免重复发请求）。
            audio = prefetched
            pianoPrefetchedAudio = nil
            pianoPrefetchedTrackID = nil
        } else {
            let target = StreamTargets.target(for: track)
            let resolution = await streams.resolve(target, intent: resume ? .restore : .userTap,
                                                   before: Deadline.after(TimeBudget.sleepAsset))
            guard pianoActive, pianoToken == token else { return }
            switch resolution {
            case .resolved(let resolved):
                audio = resolved
            case .failed(let failure):
                await failPiano(failure)
                return
            }
        }

        pianoEnvelope = 0
        pianoAppliedVolume = nil
        do {
            try await player.play(url: audio.url, headers: audio.headers,
                                  volume: effectivePianoVolume())
        } catch let failure as AppFailure {
            await failPiano(failure)
            return
        } catch {
            await failPiano(.unknown("sleep-piano-play"))
            return
        }
        guard pianoActive, pianoToken == token else {
            await player.stop()
            return
        }
        pianoPreparing = false
        pianoLive = true
        pianoSounding = true
        clearPlaybackNoticeOnSuccess()
        note("sleep.piano:prepare:ok:\(track.platform)/\(track.platformID)"
             + ",position=\(queue.position + 1),total=\(queue.tracks.count)")
        phase = derivePhase()
        updateTicker()
        publishSnapshot()
        prefetchPianoNext(queue)
    }

    /// 只预取“下一首”（当前曲由起播那次 resolve 落播放缓存；不整单缓存）。
    func prefetchPianoNext(_ queue: SleepPianoQueue) {
        guard let next = queue.next, let streams = pianoStreams else {
            pianoPrefetching = nil
            return
        }
        let nextID = next.id
        guard pianoPrefetching != nextID else { return }
        pianoPrefetching = nextID
        let target = StreamTargets.target(for: next)
        Task { [weak self] in
            let resolution = await streams.resolve(target, intent: .autoNext,
                                                   before: Deadline.after(TimeBudget.sleepAsset))
            switch resolution {
            case .resolved(let audio):
                await self?.storePianoPrefetched(audio, for: nextID)
            case .failed(let failure):
                await self?.note("sleep.piano:prefetch-failed:\(failure)", level: .info)
            }
        }
    }

    /// 存住预取的下一首音频（仍只在“它确实是当前队列的下一首”时生效，旧/迟到结果丢弃）。
    func storePianoPrefetched(_ audio: ResolvedAudio, for trackID: TrackID) {
        guard pianoActive, pianoQueue?.next?.id == trackID else { return }
        pianoPrefetchedAudio = audio
        pianoPrefetchedTrackID = trackID
    }

    // MARK: 切歌 / 播完 / 关闭 / 失败

    /// 播完（自动）或手动下一首：列表循环（末尾回到开头）；只有关键资源无效/空队列才停钢琴层。
    func advancePiano(manual: Bool) async {
        await movePiano("advance:\(manual ? "manual" : "auto")", stopIfUnmoved: true) {
            $0.advance()
        }
    }

    /// 切当前曲的唯一实现（下一首 / 播完 / 换一批共用）：先算新队列，确认真前进后才停旧播放器并取流。
    private func movePiano(_ log: String, stopIfUnmoved: Bool,
                           transition: (inout SleepPianoQueue) -> Bool) async {
        guard pianoActive else { return }
        guard var queue = pianoQueue else {
            await turnOffPiano(stopImmediately: true)
            return
        }
        let moved = transition(&queue)
        guard moved, let track = queue.current else {
            if stopIfUnmoved {
                note("sleep.piano:end")
                await turnOffPiano(stopImmediately: true)
            }
            return
        }
        note("sleep.piano:\(log)")
        pianoQueue = queue
        pianoToken &+= 1
        await pianoPlayer?.stop()
        pianoLive = false
        pianoSounding = false
        pianoEnvelope = 0
        pianoAppliedVolume = nil
        pianoPrefetching = nil
        pianoCurrent = track
        pianoPreparing = true
        phase = derivePhase()
        publishSnapshot()
        await preparePianoCurrent(resume: true)
        if pianoActive {
            phase = derivePhase()
            updateTicker()
            await applyVolumes()
            await commit()
        }
    }

    /// 关钢琴层：正在响则交给 ticker 包络淡到 0 再停；立即停（播完/无播放器）则直接收尾。
    func turnOffPiano(stopImmediately: Bool = false) async {
        guard pianoActive || pianoLive || pianoPreparing else { return }
        pianoActive = false
        pianoPreparing = false
        pianoToken &+= 1
        pianoSounding = false
        pianoPrefetching = nil
        note("sleep.piano:toggle:off")
        if stopImmediately || !pianoLive {
            await stopPianoPlayback()
        } else {
            pianoAppliedVolume = nil
        }
        if !hasAnyActive && !hasAnyLive {
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    /// 停播放器并清空钢琴层内部态（queue/current 一并清；下一次打开从歌单重新建队列）。
    func stopPianoPlayback() async {
        pianoToken &+= 1
        await pianoPlayer?.stop()
        pianoActive = false
        pianoPreparing = false
        pianoLive = false
        pianoSounding = false
        pianoEnvelope = 0
        pianoAppliedVolume = nil
        pianoPrefetching = nil
        pianoPrefetchedAudio = nil
        pianoPrefetchedTrackID = nil
        pianoQueue = nil
        pianoCurrent = nil
    }

    /// 取流/起播失败：提示 + 停钢琴层；白噪音不受影响（不拖垮其它层）。
    func failPiano(_ failure: AppFailure) async {
        note("sleep.piano:failed:\(failure)", level: .warning)
        setNotice(kind: failure == .offline ? .offline : .sourceUnavailable,
                  message: FailureCopy.sleepPianoPlayFailure(failure))
        await stopPianoPlayback()
        if !hasAnyActive && !hasAnyLive {
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    /// 播放器事件：播完→自动下一首；失败→提示并停钢琴层（白噪音继续）。
    func handlePianoEvent(_ event: SleepPianoPlayerEvent) async {
        switch event {
        case .itemEnded:
            guard pianoActive, pianoLive, phase == .playing else { return }
            await advancePiano(manual: false)
        case .itemFailed:
            guard pianoActive, pianoLive else { return }
            await failPiano(.unknown("sleep-piano-item-failed"))
        }
    }

    // MARK: 歌单快照刷新（进页/切分类触发；TTL 内不联网）

    func refreshPianoCatalogIfNeeded() async {
        guard let catalog = pianoCatalog else { return }
        let startedAt = clock()
        let snapshot = await catalog.refreshIfNeeded(now: startedAt)
        let changed = snapshot != pianoCatalogSnapshot
        pianoCatalogSnapshot = snapshot
        note("sleep.piano:catalog:count=\(snapshot.tracks.count),changed=\(changed)"
             + ",ms=\(elapsedMilliseconds(since: startedAt))")
        if changed { publishSnapshot() }
    }

    func pianoShuffleSeed() -> UInt64 {
        let seconds = Int64(clock().timeIntervalSince1970)
        return UInt64(max(0, seconds)) &+ SleepPianoPolicies.shuffleSeed
    }
}
