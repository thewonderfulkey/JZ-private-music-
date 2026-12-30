import Foundation
import JZCore

// MARK: - 页面预热（12-21 拍板：进页/切分类预热当前分类 + 6 套内置组合层；蜂窝也预热）

extension SleepEngine {
    /// 预热集合（数据驱动，不写死 soundID）：当前分类全部 + 6 套内置组合层去重，按目录顺序稳定。
    func warmupSounds(for category: SleepCategoryID) -> [SleepSound] {
        var wanted = Set(SleepCatalog.sounds(in: category).map(\.id))
        for preset in builtInPresets {
            for item in preset.mix { wanted.insert(item.soundID) }
        }
        return SleepCatalog.all.filter { wanted.contains($0.id) }
    }

    /// 预热入口（SleepModel 进页/切分类触发）。
    /// 预热只经 `SleepAssetStoring.prefetch` 写 cache：不占 owner/session/NowPlaying、不改 phase/层、
    /// 不弹 notice、不标 downloaded；离线由资产层跳过；并发/同 id 单飞/共享 in-flight 由资产层保证。
    /// 新一次预热会取消上一次（上批在途取流自然结束，已写 cache 保留）；返回即本次预热结束。
    public func prefetch(category: SleepCategoryID) async {
        if category == .piano {
            // T80：切到钢琴/进页预热 = 按 TTL 刷新精选歌单快照；不占 owner/不碰 session/不播。
            await refreshPianoCatalogIfNeeded()
            return
        }
        prefetchTask?.cancel()
        if let previous = prefetchTask { await previous.value }
        prefetchGeneration &+= 1
        let generation = prefetchGeneration
        let sounds = warmupSounds(for: category)
        guard !sounds.isEmpty else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.runPrefetch(category: category, sounds: sounds, generation: generation)
        }
        prefetchTask = task
        await task.value
        if prefetchGeneration == generation { prefetchTask = nil }
    }

    /// 执行一次预热并记录 `sleep.warmup:*`（失败静默：不 setNotice、不占 owner；诊断只写）。
    private func runPrefetch(category: SleepCategoryID, sounds: [SleepSound], generation: UInt64) async {
        guard generation == prefetchGeneration else { return }
        let startedAt = clock()
        note("sleep.warmup:start:\(category.rawValue):count=\(sounds.count)")
        let failures = await assets.prefetch(sounds)
        for id in failures.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            let failure = failures[id] ?? .unknown("warmup")
            note("sleep.warmup:failed:\(id.rawValue):\(sleepFailureToken(failure))", level: .warning)
        }
        if Task.isCancelled || generation != prefetchGeneration {
            note("sleep.warmup:cancel:\(category.rawValue)")
            return
        }
        let ok = max(0, sounds.count - failures.count)
        note("sleep.warmup:done:\(category.rawValue):ok=\(ok),failed=\(failures.count)"
             + ",ms=\(elapsedMilliseconds(since: startedAt))")
    }
}
