import Foundation
import JZCore

/// 跨平台补源：本平台全失败时，去其它平台找"同一条录音"（身份闸 + 时长差 ≤12s，D-01）。
public protocol CrossPlatformRescuing: Sendable {
    func rescueTargets(for seed: TrackSeed, before deadline: Deadline) async -> [PlaybackTarget]
}

/// 取流唯一入口。固定顺序（FR-SRC-001）：
/// 本地文件 → 播放缓存 → 离线短路 → 本平台多后端并行 → 质量择优 → 跨平台补源 → 验真 → 可用。
public actor StreamEngine: QualityStreamServing, StreamRejecting {
    private let adapters: [any StreamAdapting]
    private let transport: any HTTPTransport
    private let cache: any MediaCachePort
    private let network: any NetworkStatusPort
    private let local: any LocalAudioLocating
    private let rescue: (any CrossPlatformRescuing)?
    private let diagnostics: any DiagnosticsPort
    private let quality: QualityTier
    /// 当前曲已确认装载失败的源（FR-SRC-007）：再次解析同一首时不再作为候选。
    private var rejectedURLs: [TrackID: Set<URL>] = [:]

    public init(adapters: [any StreamAdapting], transport: any HTTPTransport,
                cache: any MediaCachePort, network: any NetworkStatusPort,
                local: any LocalAudioLocating, rescue: (any CrossPlatformRescuing)? = nil,
                diagnostics: any DiagnosticsPort, quality: QualityTier = StreamPolicies.playbackQuality) {
        self.adapters = adapters
        self.transport = transport
        self.cache = cache
        self.network = network
        self.local = local
        self.rescue = rescue
        self.diagnostics = diagnostics
        self.quality = quality
    }

    public func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                        before deadline: Deadline) async -> StreamResolution {
        await resolve(target, intent: intent, quality: quality, before: deadline,
                      cacheAfterResolve: true, upgradeForRequestedQuality: false)
    }

    /// 播放层同步当前曲的坏源集合：同一 TrackID 后续取流不再选这些 URL（T46 / FR-SRC-007）。
    /// 传空集合即清空（reducer 在黑名单重置时调用），避免与 reducer 出现第二个真源。
    public func setRejectedURLs(_ urls: [URL], for track: TrackID) async {
        if urls.isEmpty {
            rejectedURLs[track] = nil
        } else {
            rejectedURLs[track] = Set(urls)
            diagnostics.record("stream.exclude-sources track=\(track.key) n=\(urls.count)",
                               level: .info)
        }
    }

    /// 下载用：只解用户选的那一档（FR-DL-003）；下载自己落盘，不写播放缓存。
    /// 本平台只拿到低于所选档位时，继续按同一身份去其它平台找这一档
    /// （2026-12-29：《别离开》QQ 只有 128k、网易有真 FLAC）；在线播放不走这条（D-03 / FR-SRC-002）。
    public func resolve(_ target: PlaybackTarget, quality: QualityTier,
                        before deadline: Deadline) async -> StreamResolution {
        await resolve(target, intent: .userTap, quality: quality, before: deadline,
                      cacheAfterResolve: false, upgradeForRequestedQuality: true)
    }

    /// 验真/本地事实用的期望时长：优先取流 seed 的时长（B 站榜行 display.duration=0，解析 seed 带候选时长，
    /// 否则占位/码率闸会因 expected=0 全部失效）；seed 无时长时退回展示时长（普通行两者相同）。
    private func expectedDuration(for target: PlaybackTarget) -> TimeInterval {
        target.seed.duration > 0 ? target.seed.duration : target.display.duration
    }

    private func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                         quality: QualityTier, before deadline: Deadline,
                         cacheAfterResolve: Bool,
                         upgradeForRequestedQuality: Bool) async -> StreamResolution {
        let excluded = rejectedURLs[target.trackID] ?? []
        if let hit = await localOrCacheResolution(target, quality: quality,
                                                  upgradeForRequestedQuality: upgradeForRequestedQuality) {
            return hit
        }

        // 3) 离线短路：不进入换源循环、不跳歌（FR-SRC-008）
        if await network.isOffline() {
            diagnostics.record("stream.offline \(target.trackID.key)", level: .warning)
            return .failed(.offline)
        }

        // 4) 本平台多后端并行（共享同一个绝对截止时刻，禁止串行叠加，FR-SRC-002）
        let platformAdapters = adapters.filter { $0.capabilities.platforms.contains(target.seed.platform) }
        let own = await resolveParallel(target, adapters: platformAdapters,
                                        quality: quality, before: deadline, intent: intent,
                                        excluding: excluded,
                                        requireSatisfying: upgradeForRequestedQuality)
        let ownSourced = own?.withSource(recording: target.seed.recordingRef,
                                         track: target.seed.trackID)
        // 播放链（upgrade=false）沿用旧口径：本平台取到就返回；下载链（upgrade=true）要看是否达到所选档位。
        if let ownSourced,
           !upgradeForRequestedQuality || QualityPicker.satisfies(ownSourced, want: quality) {
            return resolved(ownSourced, target: target, cacheAfterResolve: cacheAfterResolve,
                            stage: "platform")
        }
        if upgradeForRequestedQuality, let ownSourced {
            let got = QualityPicker.tier(for: ownSourced.facts.measuredKbps,
                                         container: ownSourced.facts.container)
            diagnostics.record("stream.quality-below target=\(target.trackID.key)"
                               + " want=\(quality.rawValue) got=\(got.rawValue)"
                               + " backend=\(ownSourced.backend.rawValue)", level: .info)
        }

        // 5) 跨平台补源：必须过身份闸，不过闸不用（§4.6 / D-01）。
        // 触发条件 = 本平台无源，或下载链本平台只拿到低于所选档位（FR-DL-003：本平台 → 跨平台补源）。
        var best: (audio: ResolvedAudio, stage: String)? = ownSourced.map { ($0, "platform") }
        if let rescue {
            // 补源搜索只占它的子预算；候选取流/验真仍用总 deadline（搜索结束后还有时间验证）。
            // 下载选档（upgrade=true）给足 8s 搜索预算（与 SearchEngine 自身总预算一致）：
            // 4s 时任一平台慢一点就整个放弃，等于没有跨平台补源（2026-12-29）。
            let searchBudget = upgradeForRequestedQuality ? TimeBudget.downloadRescueSearch
                                                          : TimeBudget.crossPlatformRescue
            let rescueDeadline = Deadline.after(searchBudget).capped(by: deadline)
            let targets = await rescue.rescueTargets(for: target.seed, before: rescueDeadline)
            if upgradeForRequestedQuality {
                // 下载选档：并行解析全部补源候选并择优（可能拿到比本平台档位更高的真无损）。
                // 搜索没命中的平台若存在「按元数据找歌」的腿（searchesByMetadata，如 kuwo.yaohu），
                // 也要按同一录音身份补查（2026-12-29 全源连通性：《别离开》官方酷我搜索无原唱，
                // 但 kuwo.yaohu 有真 FLAC）。在线播放不走这条（D-03）。
                let rescueTargets = targets + metadataSearchTargets(for: target, already: targets)
                if !rescueTargets.isEmpty {
                    let rescued = await resolveRescue(rescueTargets, quality: quality, before: deadline,
                                                      intent: intent, excluding: excluded)
                    // 补源候选按「时长更接近（SearchRescue 原序）」返回；择优仍走唯一 QualityPicker：
                    // 只有严格更优才替换本平台结果（同分保留本平台，避免白换记录/缓存身份）。
                    if let chosen = QualityPicker.best(rescued, want: quality),
                       isBetter(chosen, than: best?.audio, want: quality) {
                        // T47：来源必须是实际候选（alternate）的身份与 TrackID，而不是目标 seed。
                        best = (chosen, "rescue")
                    }
                }
            } else {
                // 在线播放（D-03 / R2.4）：沿用旧口径——按 SearchRescue 候选顺序逐个解析，
                // 首个成功立即起播，不等其余补源候选（功能裁判 F1：不为升档让在线播放等最慢腿）。
                for alternate in targets {
                    let alternateAdapters = adapters.filter {
                        $0.capabilities.platforms.contains(alternate.seed.platform)
                    }
                    if let audio = await resolveParallel(alternate, adapters: alternateAdapters,
                                                         quality: quality, before: deadline,
                                                         intent: intent, excluding: excluded,
                                                         requireSatisfying: false) {
                        // T47：来源必须是实际候选（alternate）的身份与 TrackID，而不是目标 seed。
                        let sourced = audio.withSource(recording: alternate.seed.recordingRef,
                                                       track: alternate.seed.trackID)
                        return resolved(sourced, target: target, cacheAfterResolve: cacheAfterResolve,
                                        stage: "rescue")
                    }
                }
            }
        }
        if let best {
            return resolved(best.audio, target: target, cacheAfterResolve: cacheAfterResolve,
                            stage: best.stage)
        }

        diagnostics.record("stream.nosource \(target.trackID.key)", level: .warning)
        return .failed(.noSource)
    }

    private func isBetter(_ candidate: ResolvedAudio, than current: ResolvedAudio?,
                          want: QualityTier) -> Bool {
        guard let current else { return true }
        return QualityPicker.score(candidate, want: want) > QualityPicker.score(current, want: want)
    }

    /// 播放解析成功后把整首已验真音频异步落播放缓存（FR-PLAY-011）：
    /// 不阻塞起播；下载入口不走这里；无容器/非网络的音频不进缓存。
    private func resolved(_ audio: ResolvedAudio, target: PlaybackTarget,
                          cacheAfterResolve: Bool, stage: String) -> StreamResolution {
        let sourceKey = audio.sourceTrack?.key ?? target.trackID.key
        let sourceSeconds = Int((audio.sourceRecording?.duration ?? 0).rounded())
        diagnostics.record("stream.resolved target=\(target.trackID.key) stage=\(stage)"
                           + " backend=\(audio.backend.rawValue) source=\(sourceKey)"
                           + " sourceDuration=\(sourceSeconds) kbps=\(audio.facts.measuredKbps)"
                           + " container=\(audio.facts.container.rawValue)"
                           + " bytes=\(audio.facts.totalBytes)", level: .info)
        if cacheAfterResolve, audio.origin == .network,
           StreamPolicies.playableContainers.contains(audio.facts.container) {
            Task { [cache] in
                await cache.store(audio, for: target)
            }
        }
        return .resolved(audio)
    }

    // MARK: - 并行取流 + 择优

    private func resolveParallel(_ target: PlaybackTarget, adapters: [any StreamAdapting],
                                 quality: QualityTier,
                                 before deadline: Deadline,
                                 intent: UserIntentKind,
                                 excluding: Set<URL>,
                                 requireSatisfying: Bool = false) async -> ResolvedAudio? {
        guard !adapters.isEmpty else { return nil }
        // 下载选档（requireSatisfying）用 download 时间档案（慢腿/嗅探都更宽），在线播放沿用 playback（D-03）。
        let timing: StreamTimingProfile = requireSatisfying ? .download : .playback
        let candidates = await gatherCandidates(target, adapters: adapters,
                                                quality: quality, timing: timing,
                                                before: deadline, excluding: excluding)
        guard !candidates.isEmpty else { return nil }

        // 同一首歌换源上限 3（FR-SRC-007）；并行验真，先到先得但保留择优机会。
        // 正常口径只验前 3 条；前 3 条全部验真失败时兜底延长到剩余候选（确保第 4 条及以后能被验证）。
        // 下载选档（requireSatisfying）：前 3 条有结果但都低于所选档时（2026-12-29 真机：
        // 网易 4 条腿按完成顺序取前 3，gdstudio 的真 FLAC 恰是第 4 条，永不被验真 → 只剩 320k），
        // 同样兜底验剩余候选再统一择优；前 3 条已达所选档则仍只看前 3 条。
        let limit = min(candidates.count, StreamPolicies.maxSameSongSwitches)
        let first = Array(candidates.prefix(limit))
        let verified = await verify(first, target: target, timing: timing, before: deadline)
        let bestFirst = QualityPicker.best(verified, want: quality)
        if let bestFirst, !requireSatisfying || QualityPicker.satisfies(bestFirst, want: quality) {
            return bestFirst
        }
        let rest = Array(candidates.dropFirst(limit))
        guard !rest.isEmpty else { return bestFirst }
        let fallback = await verify(rest, target: target, timing: timing, before: deadline)
        guard !fallback.isEmpty else { return bestFirst }
        return QualityPicker.best(verified + fallback, want: quality)
    }

    private func gatherCandidates(_ target: PlaybackTarget,
                                  adapters: [any StreamAdapting],
                                  quality: QualityTier,
                                  timing: StreamTimingProfile,
                                  before deadline: Deadline,
                                  excluding: Set<URL>) async -> [StreamCandidate] {
        let seed = target.seed
        let perBackend = Deadline.after(timing.perBackend).capped(by: deadline)
        let collected = await withTaskGroup(of: [StreamCandidate].self) { group in
            for adapter in adapters {
                group.addTask {
                    // 每腿都套一道硬截止：慢腿到点就丢，绝不让它拖住整轮（FR-SRC-002）
                    await Self.race(adapter, seed: seed, quality: quality,
                                    deadline: perBackend, attemptBudget: timing.adapterAttempt)
                }
            }
            var out: [StreamCandidate] = []
            for await list in group {
                out.append(contentsOf: list)
            }
            return out
        }
        // 已确认装载失败的源不再进入验真/播放（T46 / FR-SRC-007）。
        return collected.filter { !excluding.contains($0.url) }
    }

    private static func race(_ adapter: any StreamAdapting, seed: TrackSeed,
                             quality: QualityTier,
                             deadline: Deadline,
                             attemptBudget: Duration) async -> [StreamCandidate] {
        await withTaskGroup(of: [StreamCandidate]?.self) { group in
            group.addTask {
                await adapter.candidates(for: seed, quality: quality, before: deadline,
                                         attemptBudget: attemptBudget)
            }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return nil
                }
                return []
            }
            let winner = await group.next() ?? []
            group.cancelAll()
            return winner ?? []
        }
    }

    private func verify(_ candidates: [StreamCandidate], target: PlaybackTarget,
                        timing: StreamTimingProfile,
                        before deadline: Deadline) async -> [ResolvedAudio] {
        let sniffDeadline = Deadline.after(timing.sniff).capped(by: deadline)
        let expected = expectedDuration(for: target)
        // 保留候选顺序：并行完成先后不能决定同档候选的选择（QualityPicker.best 同分取先出现的那条）。
        return await withTaskGroup(of: (Int, ResolvedAudio?).self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask {
                    let audio = await self.sniff(candidate, expectedDuration: expected,
                                                 timing: timing, before: sniffDeadline)
                    return (index, audio)
                }
            }
            var out: [(Int, ResolvedAudio)] = []
            for await (index, audio) in group {
                if let audio { out.append((index, audio)) }
            }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    private func sniff(_ candidate: StreamCandidate, expectedDuration: TimeInterval,
                       timing: StreamTimingProfile,
                       before deadline: Deadline) async -> ResolvedAudio? {
        guard !StreamVerifier.isEncryptedPackage(url: candidate.url, head: []) else { return nil }
        var headers = candidate.headers
        headers["Range"] = "bytes=0-\(StreamPolicies.sniffHeadBytes - 1)"
        if let referer = candidate.referer { headers["Referer"] = referer }
        let request = HTTPRequest(method: .get, url: candidate.url, headers: headers)
        let transport = self.transport
        // 瞬态失败（408/5xx/offline/timeout/URLSession 瞬态）在嗅探 deadline 内自动重试一次；
        // 403/429/cancelled 永不重试；每次尝试按 TimeBudget.streamSniffAttempt 封顶。
        let outcome: Result<ResolvedAudio?, AppFailure> = await RetryRunner.run(
            before: deadline,
            policy: RetryPolicies.policy(attemptBudget: timing.sniffAttempt)
        ) { attemptDeadline in
            do {
                let response = try await transport.send(request, before: attemptDeadline)
                guard response.isSuccess else { return .failure(.httpStatus(response.status)) }
                let head = [UInt8](response.body.prefix(StreamPolicies.sniffHeadBytes))
                if StreamVerifier.looksLikeMarkup(head: head) { return .success(nil) }
                guard let facts = StreamVerifier.facts(status: response.status,
                                                       headers: response.headers, head: head,
                                                       method: .rangeSniff,
                                                       declaredDuration: expectedDuration) else {
                    return .success(nil)
                }
                switch StreamVerifier.admit(candidate, facts: facts,
                                            expectedDuration: expectedDuration) {
                case .admitted(let admitted):
                    var requestHeaders = candidate.headers
                    if let referer = candidate.referer { requestHeaders["Referer"] = referer }
                    return .success(ResolvedAudio(url: candidate.url, backend: candidate.backend,
                                                  facts: admitted, identity: .same(.exactTitle),
                                                  origin: .network, headers: requestHeaders))
                case .rejected:
                    return .success(nil)
                }
            } catch let failure as AppFailure {
                return .failure(failure)
            } catch {
                return .failure(.unknown("stream-sniff-transport"))
            }
        }
        if case .success(let audio) = outcome { return audio }
        return nil
    }

    // MARK: - 本地/缓存的事实

    private func audio(at url: URL, origin: AudioOrigin, backend: BackendID,
                       duration: TimeInterval,
                       identity: IdentityVerdict = .same(.exactTitle)) -> ResolvedAudio? {
        let bytes: Int64
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            bytes = Int64(values.fileSize ?? 0)
        } catch {
            diagnostics.record("stream.local.stat-failed \(url.lastPathComponent)", level: .error)
            return nil
        }
        guard bytes > 0 else { return nil }
        let kbps = StreamVerifier.kbps(totalBytes: bytes, duration: duration)
        let facts = AudioFacts(container: StreamVerifier.sniffContainer(head: headBytes(at: url)),
                               totalBytes: bytes, measuredKbps: kbps,
                               measuredDuration: duration > 0 ? duration : nil,
                               method: .localFile)
        return ResolvedAudio(url: url, backend: backend, facts: facts,
                             identity: identity, origin: origin)
    }

    private func headBytes(at url: URL) -> [UInt8] {
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            return [UInt8](data.prefix(16))
        } catch {
            diagnostics.record("stream.head-read-failed \(url.lastPathComponent)", level: .warning)
            return []
        }
    }
}


// MARK: - 本地/缓存直取（G06：从 actor 主体拆出；T118 分享先看本地/播放缓存、不触网）

extension StreamEngine {
    /// T118：只读本地文件 / 播放缓存（不触网）。分享在「仅 Wi-Fi 下载」+ 蜂窝时要先看这里，
    /// 命中即可直接分享（不需要网络，不能被 Wi-Fi-only 拦掉）；未命中才进入联网取流。
    public func resolveLocalOrCached(_ target: PlaybackTarget) async -> StreamResolution? {
        await localOrCacheResolution(target, quality: quality, upgradeForRequestedQuality: false)
    }

    fileprivate func localOrCacheResolution(_ target: PlaybackTarget, quality: QualityTier,
                                            upgradeForRequestedQuality: Bool) async -> StreamResolution? {
        let expected = expectedDuration(for: target)
        // 1) 本地文件（已下载）—— 断网也能播；下载选档时低于所选档的本地文件不复用
        // （2026-12-29：本地/播放缓存也属于「本平台旧档」，不能拿 128k 顶「无损」）。
        if let url = await local.localURL(for: target.trackID) {
            if let localAudio = audio(at: url, origin: .localFile, backend: "localFile",
                                      duration: expected) {
                if !upgradeForRequestedQuality || QualityPicker.satisfies(localAudio, want: quality) {
                    diagnostics.record("stream.local \(target.trackID.key)", level: .info)
                    return .resolved(localAudio)
                }
                diagnostics.record("stream.local-below-quality \(target.trackID.key)"
                                   + " want=\(quality.rawValue)", level: .info)
            }
        }

        // 2) 播放缓存 —— 复用前复核身份，错歌不播；sidecar 存的是实际来源身份（T47），
        // 旧版无 schema 的 sidecar 解码失败 → identity 为 nil → 不复用。
        // 下载选档（upgrade=true）还要对照所选档位：播放缓存可能只是之前播过的 128k，
        // 不能拿它顶「无损」（否则下载链根本走不到本平台/跨平台补源）。
        if let url = await cache.cachedURL(for: target.trackID) {
            let identity = await cache.cachedIdentity(for: target.trackID)
            let verdict = identity.map {
                IdentityEngine.verdict(target.seed.recordingRef, $0)
            } ?? .different
            // T124（第二轮）：缓存复用必须对称判同一条录音（live 源不得拿 studio 缓存，反之亦然）。
            let same = identity.map {
                IdentityEngine.sameRecording(target.seed.recordingRef, $0)
            } ?? false
            if same, verdict.isSame,
               let cacheAudio = audio(at: url, origin: .playbackCache, backend: "playbackCache",
                                      duration: expected, identity: verdict) {
                if !upgradeForRequestedQuality || QualityPicker.satisfies(cacheAudio, want: quality) {
                    diagnostics.record("stream.cache \(target.trackID.key)", level: .info)
                    return .resolved(cacheAudio)
                }
                diagnostics.record("stream.cache-below-quality \(target.trackID.key)"
                                   + " want=\(quality.rawValue)", level: .info)
            } else {
                diagnostics.record("stream.cache-reject \(target.trackID.key) reason=identity",
                                   level: .warning)
            }
        }
        return nil
    }
}

// MARK: - 补源解析（G06：从 actor 主体拆出；仅下载选档等全部补源候选择优，在线播放不走这里）

extension StreamEngine {
    /// 下载选档的音源补全：SearchRescue 没搜到的平台，若有按元数据找歌的腿（`searchesByMetadata`，
    /// 如 kuwo.yaohu：按歌名+歌手搜并过身份闸），按同一录音身份补一个元数据种子去试；
    /// 种子 platformID 留空 → ID 型腿自动无候选，不会乱查；在线播放不走这里（D-03）。
    fileprivate func metadataSearchTargets(for target: PlaybackTarget,
                                          already: [PlaybackTarget]) -> [PlaybackTarget] {
        let covered = Set(already.map(\.seed.platform)).union([target.seed.platform])
        return MusicPlatform.onlineCases.compactMap { platform in
            guard !covered.contains(platform),
                  adapters.contains(where: {
                      $0.capabilities.platforms.contains(platform) && $0.capabilities.searchesByMetadata
                  }) else { return nil }
            let seed = target.seed.metadataSeed(on: platform)
            return PlaybackTarget(display: target.display, seed: seed)
        }
    }

    /// 补源候选并行取流/验真（单个平台仍复用 `resolveParallel`：前 3 条 + 兜底验剩余）。
    /// 返回顺序保持 `SearchRescue` 给的候选顺序（时长差小在前），同分时保留更接近的那条。
    fileprivate func resolveRescue(_ targets: [PlaybackTarget], quality: QualityTier,
                               before deadline: Deadline, intent: UserIntentKind,
                               excluding: Set<URL>) async -> [ResolvedAudio] {
        let allAdapters = adapters
        return await withTaskGroup(of: (Int, ResolvedAudio?).self) { group in
            for (index, alternate) in targets.enumerated() {
                let alternateAdapters = allAdapters.filter {
                    $0.capabilities.platforms.contains(alternate.seed.platform)
                }
                guard !alternateAdapters.isEmpty else { continue }
                group.addTask {
                    guard let audio = await self.resolveParallel(alternate,
                                                                 adapters: alternateAdapters,
                                                                 quality: quality,
                                                                 before: deadline,
                                                                 intent: intent,
                                                                 excluding: excluding,
                                                                 requireSatisfying: true) else {
                        return (index, nil)
                    }
                    return (index, audio.withSource(recording: alternate.seed.recordingRef,
                                                    track: alternate.seed.trackID))
                }
            }
            var out: [(Int, ResolvedAudio)] = []
            for await (index, audio) in group {
                if let audio { out.append((index, audio)) }
            }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

}
