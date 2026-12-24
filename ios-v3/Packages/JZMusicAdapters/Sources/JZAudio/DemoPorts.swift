#if DEBUG
import Foundation
import JZCore
import JZDomain

/// 只在 DEBUG/UI 用例里用的演示端口：让播放页在没有网络、没有真音频时也能走完整条播放链。
/// 组成：假音频（自己走时间）+ 假取流（返回一个占位地址）+ 假歌词（带逐字）。
public final class AudioPortDemo: AudioPlayerPort, @unchecked Sendable {
    private let broadcaster = EventBroadcaster<AudioPlayerEvent>()
    private let lock = NSLock()
    private let fixedDuration: TimeInterval = 240 // gate-g01-ok 演示数据
    private var position: TimeInterval = 0
    private var ticker: Task<Void, Never>?

    public init() {}

    public func events() async -> AsyncStream<AudioPlayerEvent> {
        broadcaster.stream()
    }

    public func load(_ url: URL, at position: TimeInterval) async throws(AppFailure) {
        stopTicker()
        lock.lock()
        self.position = position
        lock.unlock()
        broadcaster.emit(.ready(duration: fixedDuration))
    }

    public func play() async {
        startTicker()
    }

    public func pause() async {
        stopTicker()
    }

    public func stop() async {
        stopTicker()
        lock.lock()
        position = 0
        lock.unlock()
    }

    public func seek(to position: TimeInterval) async -> TimeInterval {
        lock.lock()
        self.position = position
        lock.unlock()
        broadcaster.emit(.tick(position: position, duration: fixedDuration))
        return position
    }

    public func duration() async -> TimeInterval {
        fixedDuration
    }

    private func startTicker() {
        stopTicker()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let tick = Duration.milliseconds(250) // gate-g01-ok 演示节拍
                    try await ContinuousClock().sleep(for: tick)
                } catch {
                    return
                }
                guard let self else { return }
                self.lock.lock()
                self.position = min(self.position + 0.25, self.fixedDuration)
                let current = self.position
                self.lock.unlock()
                self.broadcaster.emit(.tick(position: current, duration: self.fixedDuration))
                if current >= self.fixedDuration {
                    self.broadcaster.emit(.ended)
                    return
                }
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }
}

/// 假取流：不联网，直接给一条"已验真"的音频，播放器由 AudioPortDemo 接管。
public struct DemoStream: QualityStreamServing {
    public init() {}

    public func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                        before deadline: Deadline) async -> StreamResolution {
        resolution(target)
    }

    public func resolve(_ target: PlaybackTarget, quality: QualityTier,
                        before deadline: Deadline) async -> StreamResolution {
        resolution(target)
    }

    private func resolution(_ target: PlaybackTarget) -> StreamResolution {
        let facts = AudioFacts(container: .mp3, totalBytes: 4_320_000, measuredKbps: 128,
                               measuredDuration: 240, method: .localFile) // gate-g01-ok 演示数据
        let audio = ResolvedAudio(url: URL(fileURLWithPath: "/tmp/jz-demo.mp3"),
                                  backend: "demo", facts: facts,
                                  identity: .same(.exactTitle), origin: .localFile)
        return .resolved(audio)
    }
}

/// 假歌词：24 行，每 4 行带逐字，声明的总时长 240s。
public struct DemoLyrics: LyricsServing {
    public init() {}

    public func lyrics(for song: DisplayedTrack, audioDuration: TimeInterval) async -> LyricsOutcome {
        LyricsOutcome.loaded(DemoLyrics.document(for: song))
    }

    static func document(for song: DisplayedTrack) -> LyricsDocument {
        let texts = [
            "\(song.title) - \(song.artistLine)",
            "词：演示",
            "曲：演示",
            "编曲：演示",
            "故事的小黄花",
            "从出生那年就飘着",
            "童年的荡秋千",
            "随记忆一直晃到现在",
            "吹着前奏望着天空",
            "我想起花瓣试着掉落",
            "为你翘课的那一天",
            "花落的那一天",
            "教室的那一间",
            "我怎么看不见",
            "消失的下雨天",
            "我好想再淋一遍",
            "没想到失去的勇气我还留着",
            "好想再问一遍",
            "你会等待还是离开",
            "刮风这天我试过握着你手",
            "但偏偏雨渐渐大到我看你不见",
            "还要多久我才能在你身边",
            "等到放晴的那天也许我会比较好一点",
            "从前从前有个人爱你很久",
        ]
        let lines = texts.enumerated().map { index, text -> LyricLine in
            let start = index * 8_000
            guard index > 0, index % 4 == 0 else {
                return LyricLine(startMs: start, text: text)
            }
            let characters = Array(text)
            let step = characters.isEmpty ? 0 : 5_000 / characters.count
            let words = characters.enumerated().map { offset, character in
                LyricWord(text: String(character), startMs: start + offset * step,
                          durationMs: step)
            }
            return LyricLine(startMs: start, text: text, words: words)
        }
        return LyricsDocument(lines: lines, source: "demo", alignment: nil,
                              declaredDuration: 240) // gate-g01-ok 演示数据
    }
}

/// 演示通知权限：恒已授权（demo / UI 用例不弹系统通知权限窗，也不读写真实系统授权状态）。
public struct DemoDownloadNotificationPermission: DownloadNotificationPermissioning {
    public init() {}

    public func status() async -> DownloadNotificationPermission { .authorized }
    public func request() async -> DownloadNotificationPermission { .authorized }
}
#endif
