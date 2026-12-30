import Foundation
import JZCore

/// 取词唯一入口（FR-LYR-001）：缓存 → 网络六源 + 本地旁车并行 → 身份闸/选词/对齐 → 只缓存过了闸的网络词。
/// 本地导入曲目（platform == .local）不读写网络词缓存：旁车是唯一真值源，随编辑/删除变化。
public actor LyricsEngine: LyricsServing {
    private let adapters: [any LyricsAdapting]
    private let cache: any LyricsCachePort
    private let diagnostics: any DiagnosticsPort
    private let budget: Duration
    private var inFlight: [String: Task<LyricsOutcome, Never>] = [:]

    public init(adapters: [any LyricsAdapting], cache: any LyricsCachePort,
                diagnostics: any DiagnosticsPort, budget: Duration = TimeBudget.lyrics) {
        self.adapters = adapters
        self.cache = cache
        self.diagnostics = diagnostics
        self.budget = budget
    }

    public func lyrics(for song: DisplayedTrack, audioDuration: TimeInterval) async -> LyricsOutcome {
        let key = IdentityEngine.identityKey(song.recordingRef)
        // 本地导入的曲目只认本地旁车：旁车随编辑/删除变化，不能拿 4 小时网络词缓存挡住它。
        let localTrack = song.platform == .local
        if !localTrack, let hit = await freshCachedDocument(for: song) {
            if LyricsPolicy.isTrustworthy(hit, audioDuration: audioDuration) {
                diagnostics.record("lyrics.cache \(song.id.key)", level: .info)
                if LyricsPolicy.isInstrumentalNotice(hit) {
                    diagnostics.record("lyrics.instrumental-notice \(song.id.key)", level: .info)
                    return .empty(.instrumental)
                }
                return .loaded(hit)
            }
            diagnostics.record("lyrics.cache-rejected-quality \(song.id.key)", level: .warning)
        }
        if let running = inFlight[key] {
            return await running.value
        }
        let deadline = Deadline.after(budget)
        let task = Task { await self.collect(song, audioDuration: audioDuration, before: deadline) }
        inFlight[key] = task
        let collected = await task.value
        inFlight[key] = nil
        let outcome = finalOutcome(collected, for: song)
        if case .loaded(let document) = outcome,
           !localTrack, document.source != .local {
            let entry = LyricsCacheEntry(identity: song.recordingRef, document: document,
                                         savedAt: Date())
            await cache.store(entry, for: song.id)
        }
        return outcome
    }

    /// T94：纯音乐（标题/专辑显式声明或曲风标签「纯音乐」）没有歌词是正常状态；
    /// 只有在没拿到可用歌词时改判 `.empty(.instrumental)`，有可信词仍以词为准。
    private func finalOutcome(_ outcome: LyricsOutcome, for song: DisplayedTrack) -> LyricsOutcome {
        if case .loaded(let document) = outcome {
            if LyricsPolicy.isInstrumentalNotice(document) {
                diagnostics.record("lyrics.instrumental-notice \(song.id.key)", level: .info)
                return .empty(.instrumental)
            }
            return outcome
        }
        guard LyricsPolicy.isInstrumental(title: song.title, album: song.album) else { return outcome }
        diagnostics.record("lyrics.instrumental \(song.id.key)", level: .info)
        return .empty(.instrumental)
    }

    // MARK: - 缓存

    private func freshCachedDocument(for song: DisplayedTrack) async -> LyricsDocument? {
        guard let entry = await cache.entry(for: song.id) else { return nil }
        guard LyricsPolicies.isFresh(entry.savedAt) else {
            diagnostics.record("lyrics.cache-expired \(song.id.key)", level: .info)
            return nil
        }
        let candidate = LyricsCandidate(document: entry.document, role: .official,
                                        claimedIdentity: entry.identity)
        guard LyricsPolicy.admit(candidate, song: song.recordingRef) else {
            diagnostics.record("lyrics.cache-identity-mismatch \(song.id.key)", level: .warning)
            return nil
        }
        return entry.document
    }

    // MARK: - 一轮取词

    private func collect(_ song: DisplayedTrack, audioDuration: TimeInterval,
                         before deadline: Deadline) async -> LyricsOutcome {
        let results = await gather(song, before: deadline)
        let candidates = results.flatMap(\.candidates)
        guard !candidates.isEmpty else { return classify(results) }
        let outcome = LyricsPolicy.decide(candidates, song: song.recordingRef,
                                          audioDuration: audioDuration)
        diagnostics.record("lyrics.outcome \(song.id.key) \(String(describing: outcome))",
                           level: .info)
        return outcome
    }

    /// 各词源（网络六源 + 本地旁车）并行，每条源各自 2.5s 硬截止，整轮再套 8s 硬截止。
    private func gather(_ song: DisplayedTrack, before deadline: Deadline) async -> [LyricsFetchResult] {
        guard !adapters.isEmpty else { return [] }
        let perSource = Deadline.after(LyricsPolicies.perSource).capped(by: deadline)
        let adapters = self.adapters
        let expected = adapters.count
        return await withTaskGroup(of: LyricsFetchResult?.self) { group in
            for adapter in adapters {
                group.addTask {
                    await adapter.candidates(for: song, before: perSource)
                }
            }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return nil
                }
                return nil
            }
            var out: [LyricsFetchResult] = []
            for await item in group {
                guard let item else {
                    group.cancelAll()
                    continue
                }
                out.append(item)
                if out.count == expected {
                    group.cancelAll()
                    break
                }
            }
            return out
        }
    }

    private func classify(_ results: [LyricsFetchResult]) -> LyricsOutcome {
        let failures = results.compactMap { result -> AppFailure? in
            if case .unavailable(let failure) = result { return failure }
            return nil
        }
        guard !failures.isEmpty else { return .empty(.noCandidate) }
        guard failures.count == results.count else { return .empty(.noCandidate) }
        if failures.contains(.offline) { return .failed(.offline) }
        if failures.allSatisfy({ $0 == .timeout || $0 == .cancelled }) {
            return .failed(.timeout)
        }
        return .failed(failures[0])
    }
}
