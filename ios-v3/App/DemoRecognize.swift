#if DEBUG
import Foundation
import JZCore
import JZDomain

// M7-S1 识曲离线演示夹具（仅 DEBUG；只在 `JZ_DEMO=1` 时由 `AppContainerRecognize` 装配）。
//
// 口径：
// - 确定性夹具，不读网络/文件、不碰真实麦克风：权限按场景直接给结论，采集 PCM 全在内存合成；
// - 不引用 AppContainer/UI 类型（只 Foundation + JZCore + JZDomain）；不改 `DemoSearch` / `DemoMode.tracks` / SDK 夹具；
// - 轨道名带 `Demo` 前缀且与既有发现/搜索/收藏/最近夹具不重名（不污染其它 UI 用例断言）；
// - 历史、设置、播放暂停仍用真实组件（`LibraryStore` / `SettingsStore` / `PlaybackRecognizePauser`），
//   只有「麦克风 / 两通道 / 指纹 / 节拍 / 搜歌」换成离线件；`DemoRecognizeSearch` 绝不联网。
//
// 场景变量（`JZ_RECOGNIZE_SCENARIO`，大小写不敏感；兼容旧名 `JZ_RECOGNIZE`；默认 `ok`）：
// | 场景 | 权限 | 采集 | 酷狗通道 | 网易通道 | 预期 UI（`RecognizeUITests` 断言） |
// |---|---|---|---|---|---|
// | `ok` | 通过 | 正常 12s PCM | 6 tick 早命中，候选 `Demo 识曲 原唱`/`Demo 歌手`/240s/mark original | 早命中不请求 | 结果卡=主 studio；其它版本=片段/Live/翻唱（3）；可播 |
// | `clip` | 通过 | 正常 | 候选 0=108s 片段（同歌手、mark original）+ 候选 1=studio 240s；搜索含片段+studio+Live | 不请求 | 主结果必须是 studio 240s，不是 `(片段)` |
// | `cover` | 通过 | 正常 | 候选 0=`Demo 翻唱`/`Demo 翻唱者`/238s/mark cover + 候选 1=studio 240s/mark original | 不请求 | 翻唱不抢主结果；卡面=平台原唱 studio，badge 非空 |
// | `singer` | 通过 | 正常 | 候选 `Demo 同名歌`/`Demo 甲`/200s/mark unknown；搜索只有 `Demo 同名歌`/`Demo 乙`/202s | 不请求 | 同名不同歌手不自动播：无播放键 + 提示；其它版本有乙版且可播 |
// | `nomatch` | 通过 | 正常 | 空 | 空 | `这次没听出来` + `再听一次` |
// | `channelfail` | 通过 | 正常 | `.failure(.offline)` | `.failure(.offline)` | `识别没成功` + 失败说明（含酷狗/网易原因）+ `再试一次` |
// | `noperm` | 拒绝 | 不采集 | 不请求 | 不请求 | `需要麦克风权限` + 设置引导 + `去设置` + `再试一次` |
// | `quiet` | 通过 | peak=0.001（几乎无声） | 空 | 空 | `几乎没听到声音`（在采集校验处就失败，不走通道） |
// | `single` | 通过 | 正常 | 6s 早问返回空；满 12s 返回 studio 240s | `.failure(.unknown("recognize-fingerprint-missing"))` | 网易不可用降级为酷狗：结果卡出现、证据含酷狗、可播 |
//
// 其它调试变量：
// - `JZ_RECOGNIZE_TICK_MS`：覆盖 demo 每 tick 的墙钟耗时（默认 250ms；1 tick 在引擎里算 1 秒，
//   所以默认 6s 早命中约 1.5s、满 12s 约 3s）。仅调试/时序确定性用，不改变引擎语义；
// - `JZ_RECOGNIZE_SINGLE_CHANNEL=1`：未显式指定场景或场景为 `ok` 时按 `single` 走（D-16 单通道降级演练）；
// - `JZ_RECOGNIZE_RESET_HISTORY=1`：demo 启动时经 `LibraryStore.clearRecognizeHistory()` 清一次历史
//   （供历史用例确定性；仍走同一个 LibraryStore，不另造存储）。

// MARK: - 场景

enum DemoRecognizeScenario: String, CaseIterable, Sendable {
    case ok
    case clip
    case cover
    case singer
    case nomatch
    case channelfail
    case noperm
    case quiet
    case single

    static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment)
        -> DemoRecognizeScenario {
        let raw = (environment["JZ_RECOGNIZE_SCENARIO"] ?? environment["JZ_RECOGNIZE"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let singleChannel = environment["JZ_RECOGNIZE_SINGLE_CHANNEL"] == "1"
        if let scenario = DemoRecognizeScenario(rawValue: raw) {
            if scenario == .ok, singleChannel { return .single }
            return scenario
        }
        if singleChannel { return .single }
        return .ok
    }
}

enum DemoRecognizeTiming {
    /// 默认每 tick 墙钟 250ms（引擎 1 tick = 1 秒）。
    static let defaultTickMillis = 250
    /// 电平推送间隔（只影响聆听时的电平条动画）。
    static let levelEmitMillis = 120
    static let tickOverrideKey = "JZ_RECOGNIZE_TICK_MS"

    static func tickMillis(environment: [String: String] = ProcessInfo.processInfo.environment) -> Int {
        guard let raw = environment[tickOverrideKey],
              let value = Int(raw), value > 0 else {
            return defaultTickMillis
        }
        return value
    }
}

// MARK: - 夹具曲目 / 候选

enum DemoRecognizeFixtures {
    // 夹具曲长（秒；用 Double 常量，避免 `duration:` 实参 / `TimeInterval =` 数字触发 G01）
    static let mainLength: Double = 240
    static let clipLength: Double = 108
    static let liveLength: Double = 250
    static let coverLength: Double = 238
    static let sameALength: Double = 200
    static let sameBLength: Double = 202

    // 轨道（搜索语料；cover 场景不含 `Demo 翻唱者` 的歌，避免翻唱候选 strict 命中）
    static let mainTrack = makeTrack(raw: "demo-rec-main", title: "Demo 识曲 原唱",
                                     artist: "Demo 歌手", album: "Demo 专辑", duration: mainLength)
    static let clipTrack = makeTrack(raw: "demo-rec-clip", title: "Demo 识曲 原唱 (片段)",
                                     artist: "Demo 歌手", album: "Demo 专辑", duration: clipLength)
    static let liveTrack = makeTrack(raw: "demo-rec-live", title: "Demo 识曲 原唱 (Live)",
                                     artist: "Demo 歌手", album: "Demo 专辑", duration: liveLength)
    static let coverVariantTrack = makeTrack(raw: "demo-rec-cover", title: "Demo 识曲 原唱 (翻唱)",
                                             artist: "Demo 翻唱者", album: "Demo 翻唱专辑", duration: coverLength)
    static let sameSongATrack = makeTrack(raw: "demo-rec-same-a", title: "Demo 同名歌",
                                          artist: "Demo 甲", album: "Demo 同名专辑", duration: sameALength)
    static let sameSongBTrack = makeTrack(raw: "demo-rec-same-b", title: "Demo 同名歌",
                                          artist: "Demo 乙", album: "Demo 同名专辑", duration: sameBLength)

    static let searchCorpusAll: [DisplayedTrack] = [
        mainTrack, clipTrack, liveTrack, coverVariantTrack, sameSongBTrack,
    ]
    /// `cover` 场景：搜索语料里没有 `Demo 翻唱者` 的翻唱曲 → 候选 0 关键词返回空（不抢主结果）。
    static let searchCorpusCover: [DisplayedTrack] = [mainTrack, clipTrack, liveTrack, sameSongBTrack]

    static func searchCorpus(for scenario: DemoRecognizeScenario) -> [DisplayedTrack] {
        scenario == .cover ? searchCorpusCover : searchCorpusAll
    }

    // 候选（channel = kugou；rank 即通道官方序）
    static func mainCandidate(rank: Int) -> RecognizeCandidate {
        RecognizeCandidate(title: "Demo 识曲 原唱", artists: ["Demo 歌手"], album: "Demo 专辑",
                           duration: mainLength, channel: .kugou, rank: rank, originalMark: .original)
    }

    static func clipCandidate(rank: Int) -> RecognizeCandidate {
        RecognizeCandidate(title: "Demo 识曲 原唱 (片段)", artists: ["Demo 歌手"], album: "Demo 专辑",
                           duration: clipLength, channel: .kugou, rank: rank, originalMark: .original)
    }

    static func coverCandidate(rank: Int) -> RecognizeCandidate {
        RecognizeCandidate(title: "Demo 翻唱", artists: ["Demo 翻唱者"], album: "Demo 翻唱专辑",
                           duration: coverLength, channel: .kugou, rank: rank, originalMark: .cover)
    }

    static func sameNameCandidate(rank: Int) -> RecognizeCandidate {
        RecognizeCandidate(title: "Demo 同名歌", artists: ["Demo 甲"], album: "Demo 同名专辑",
                           duration: sameALength, channel: .kugou, rank: rank, originalMark: .unknown)
    }

    // 采集夹具（8k 单声道 Int16；整段 12s = 192000 字节）
    static let normalAmplitude: Int16 = 8_192
    static let normalPeak: Float = 0.25
    static let quietAmplitude: Int16 = 16
    static let quietPeak: Float = 0.001
    static let levelValue: Float = 0.4
    /// 满时长采集字节数（12s × 8000 × 2）；`single` 场景用它区分「6s 早问」与「满时长轮」。
    static let fullCaptureBytes = RecognizePolicies.fingerprintWindowSeconds
        * RecognizePolicies.sampleRate * 2

    private static func makeTrack(raw: String, title: String, artist: String, album: String,
                                  duration: TimeInterval) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: raw),
                       title: title, artists: [artist], album: album,
                       duration: duration, coverURL: nil, platform: .qq)
    }
}

// MARK: - 离线搜索（SearchServing；按关键词过滤夹具，绝不联网、不写搜索历史）

struct DemoRecognizeSearch: SearchServing {
    private let corpus: [DisplayedTrack]

    init(scenario: DemoRecognizeScenario) {
        self.corpus = DemoRecognizeFixtures.searchCorpus(for: scenario)
    }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        let matched = Self.match(request.trimmedText, in: corpus)
        return SearchOutcome(request: request, songs: matched, platformStatus: [],
                             mergedCount: matched.count, dedupedCount: 0, hasMore: false)
    }

    func suggest(_ prefix: String) async -> [Suggestion] {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return corpus
            .filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
            .map { Suggestion(text: $0.title, platform: $0.platform) }
    }

    /// 关键词分词匹配：每个词都要在「歌名 + 歌手 + 专辑」里出现；
    /// 括号与版本词（片段/Live/翻唱/伴奏/Remix）只用于过滤、不参与匹配：
    /// - `"Demo 识曲 原唱 Demo 歌手"`（候选解析）→ 主 studio / 片段 / Live（同一歌手）；
    /// - `"Demo 识曲 原唱 (片段) Demo 歌手"` → 同上（片段候选仍能搜到 studio 供结果闸挑选）；
    /// - `"Demo 翻唱 Demo 翻唱者"`（cover 场景候选 0）→ 语料里没有翻唱者 → 空；
    /// - `"Demo 同名歌 Demo 甲"`（singer 场景候选）→ 语料里没有甲版 → 空；
    /// - `"Demo 识曲 原唱"`（宽搜）→ studio + 片段 + Live + 翻唱版本；
    /// - `"Demo 同名歌"`（singer 宽搜）→ 只有乙版。
    private static func match(_ keyword: String, in corpus: [DisplayedTrack]) -> [DisplayedTrack] {
        let tokens = keyword
            .split(whereSeparator: { $0.isWhitespace })
            .map { token -> String in
                String(token).trimmingCharacters(in: CharacterSet(charactersIn: "()（）[]【】"))
            }
            .filter { token in
                !token.isEmpty && !variantWords.contains(token.lowercased())
            }
        guard !tokens.isEmpty else { return [] }
        return corpus.filter { track in
            let haystack = [track.title, track.artistLine, track.album].joined(separator: " ")
            return tokens.allSatisfy { haystack.localizedCaseInsensitiveContains($0) }
        }
    }

    private static let variantWords: Set<String> = [
        "片段", "live", "翻唱", "cover", "伴奏", "remix", "现场", "原版",
    ]
}

// MARK: - 酷狗通道（离线）

struct DemoRecognizeKugou: RecognizeChannelPort {
    let channel: RecognizeChannel = .kugou
    private let scenario: DemoRecognizeScenario

    init(scenario: DemoRecognizeScenario) {
        self.scenario = scenario
    }

    func identify(pcm: Data, before deadline: Deadline) async -> Result<[RecognizeCandidate], AppFailure> {
        _ = deadline
        switch scenario {
        case .ok:
            return .success([DemoRecognizeFixtures.mainCandidate(rank: 0)])
        case .clip:
            return .success([
                DemoRecognizeFixtures.clipCandidate(rank: 0),
                DemoRecognizeFixtures.mainCandidate(rank: 1),
            ])
        case .cover:
            return .success([
                DemoRecognizeFixtures.coverCandidate(rank: 0),
                DemoRecognizeFixtures.mainCandidate(rank: 1),
            ])
        case .singer:
            return .success([DemoRecognizeFixtures.sameNameCandidate(rank: 0)])
        case .nomatch, .quiet, .noperm:
            return .success([])
        case .channelfail:
            return .failure(.offline)
        case .single:
            // 6s 早问（短快照）不命中；满 12s 才命中 → 满时长轮网易同时失败，验证降级出结果。
            guard pcm.count >= DemoRecognizeFixtures.fullCaptureBytes else { return .success([]) }
            return .success([DemoRecognizeFixtures.mainCandidate(rank: 0)])
        }
    }
}

// MARK: - 网易通道（离线）

struct DemoRecognizeNetease: RecognizeChannelPort {
    let channel: RecognizeChannel = .netease
    private let scenario: DemoRecognizeScenario

    init(scenario: DemoRecognizeScenario) {
        self.scenario = scenario
    }

    func identify(pcm: Data, before deadline: Deadline) async -> Result<[RecognizeCandidate], AppFailure> {
        _ = pcm
        _ = deadline
        switch scenario {
        case .channelfail:
            return .failure(.offline)
        case .single:
            return .failure(.unknown("recognize-fingerprint-missing"))
        case .ok, .clip, .cover, .singer, .nomatch, .quiet, .noperm:
            return .success([])
        }
    }
}

// MARK: - 离线采集（权限 / 内存 PCM / 峰值 / 电平）

actor DemoRecognizeCapture: RecognizeAudioCapturePort {
    private let scenario: DemoRecognizeScenario
    private var levelContinuations: [UUID: AsyncStream<Float>.Continuation] = [:]
    private var levelTask: Task<Void, Never>?

    init(scenario: DemoRecognizeScenario) {
        self.scenario = scenario
    }

    func beginSession() async throws(AppFailure) {}

    func endSession() async {}

    func requestPermission() async -> Bool {
        scenario != .noperm
    }

    func startCapture() async throws(AppFailure) {
        stopLevelTask()
        levelTask = Task { [weak self] in
            guard let self else { return }
            await self.emitLevels()
        }
    }

    /// 6s 早问时的已采片段（引擎用 `snapshot()` 做早问；6s = 96000 字节，满足酷狗最小采集）。
    func snapshot() async -> RecognizeCaptureSnapshot {
        Self.makeSnapshot(seconds: RecognizePolicies.earlyAskSeconds, scenario: scenario)
    }

    /// 满时长收尾（12s = 192000 字节；满足网易 11s 门槛与指纹 12s 窗口）。
    func stopCapture() async -> RecognizeCaptureSnapshot {
        stopLevelTask()
        finishLevels()
        return Self.makeSnapshot(seconds: RecognizePolicies.fingerprintWindowSeconds,
                                 scenario: scenario)
    }

    func cancelCapture() async {
        stopLevelTask()
        finishLevels()
    }

    func levels() async -> AsyncStream<Float> {
        let (stream, continuation) = AsyncStream<Float>.makeStream()
        let id = UUID()
        levelContinuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropLevel(id) }
        }
        return stream
    }

    // MARK: - 电平

    private func emitLevels() async {
        while !Task.isCancelled {
            for continuation in levelContinuations.values {
                continuation.yield(DemoRecognizeFixtures.levelValue)
            }
            do {
                try await Task.sleep(for: .milliseconds(DemoRecognizeTiming.levelEmitMillis))
            } catch {
                return
            }
        }
    }

    private func stopLevelTask() {
        levelTask?.cancel()
        levelTask = nil
    }

    /// 与真实采集同口径：`stopCapture`/`cancelCapture` 收尾时结束当前所有电平订阅者，下一轮重新 `levels()`。
    private func finishLevels() {
        for continuation in levelContinuations.values {
            continuation.finish()
        }
        levelContinuations.removeAll()
    }

    private func dropLevel(_ id: UUID) {
        levelContinuations[id] = nil
    }

    // MARK: - 合成 PCM（只在内存；不写文件、不落盘）

    private static func makeSnapshot(seconds: Int, scenario: DemoRecognizeScenario)
        -> RecognizeCaptureSnapshot {
        let frames = max(0, seconds * RecognizePolicies.sampleRate)
        let quiet = scenario == .quiet
        let amplitude = quiet ? DemoRecognizeFixtures.quietAmplitude : DemoRecognizeFixtures.normalAmplitude
        let peak = quiet ? DemoRecognizeFixtures.quietPeak : DemoRecognizeFixtures.normalPeak
        var samples = [Int16](repeating: 0, count: frames)
        for index in 0..<frames {
            samples[index] = index.isMultiple(of: 2) ? amplitude : -amplitude
        }
        let pcm = samples.withUnsafeBytes { Data($0) }
        return RecognizeCaptureSnapshot(pcm: pcm, peak: peak)
    }
}

// MARK: - 离线节拍（1 tick = 引擎的 1 秒；墙钟 0.25s/tick）

struct DemoRecognizeTicker: RecognizeTicking {
    private let tickMillis: Int

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.tickMillis = DemoRecognizeTiming.tickMillis(environment: environment)
    }

    func tick() async throws {
        try await Task.sleep(for: .milliseconds(tickMillis))
    }
}

// MARK: - 「去设置」离线端口（记录调用，不真跳系统设置）

actor DemoSettingsOpener: SystemSettingsOpening {
    private(set) var openCount = 0

    func openAppSettings() async {
        openCount += 1
    }
}
#endif
