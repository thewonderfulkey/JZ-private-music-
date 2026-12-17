import Foundation
import JZCore

/// 心动信号状态唯一写者（T7）：`Data/HeartbeatState.json`（`JSONFileStore` 信封，schema 1）。
///
/// payload = `{ events, dislikedSongs, dislikedArtists }`：
/// - `events`：已关闭的播放事件，按时间升序；上限 `HeartbeatPolicies.maxPlayEvents`（保留最近）；
/// - `dislikedSongs`：不感兴趣歌曲（`TrackID`，硬排除）；
/// - `dislikedArtists`：不感兴趣歌手（主歌手，`×0.15`，直到一键恢复）。
///
/// 读：懒加载 + 幂等；坏文件 → 空 + 诊断（不崩）；新实例重载。
/// 写：每次变更落盘（失败只记诊断，不崩）；不读/写真实 Documents（`FileStore` 由 App 注入）。
public actor HeartbeatSignalStore: HeartbeatSignalStoring {
    /// 落盘载荷（自定义 Codable 结构；字段名固定，见计划 §8.1）。
    public struct State: Codable, Equatable, Sendable {
        public var events: [HeartbeatPlayEvent]
        public var dislikedSongs: [TrackID]
        public var dislikedArtists: [String]

        public init(events: [HeartbeatPlayEvent] = [],
                    dislikedSongs: [TrackID] = [],
                    dislikedArtists: [String] = []) {
            self.events = events
            self.dislikedSongs = dislikedSongs
            self.dislikedArtists = dislikedArtists
        }
    }

    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    private var events: [HeartbeatPlayEvent] = []
    private var dislikedSongSet: Set<TrackID> = []
    private var dislikedArtistSet: Set<String> = []
    private var loaded = false

    public init(files: any FileStore,
                path: String = HeartbeatPolicies.stateFilePath,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    /// 显式预热（幂等）；其余访问也会按需懒加载。
    public func load() async {
        await ensureLoaded()
    }

    // MARK: - HeartbeatSignalStoring

    public func events() async -> [HeartbeatPlayEvent] {
        await ensureLoaded()
        return events
    }

    public func append(_ event: HeartbeatPlayEvent) async {
        await ensureLoaded()
        events.append(event)
        let overflow = events.count - HeartbeatPolicies.maxPlayEvents
        if overflow > 0 {
            events.removeFirst(overflow)
        }
        await persist()
    }

    public func dislikedSongs() async -> Set<TrackID> {
        await ensureLoaded()
        return dislikedSongSet
    }

    public func dislikedArtists() async -> Set<String> {
        await ensureLoaded()
        return dislikedArtistSet
    }

    public func dislike(track: TrackID, artist: String?) async {
        await ensureLoaded()
        dislikedSongSet.insert(track)
        if let artist {
            let trimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { dislikedArtistSet.insert(trimmed) }
        }
        await persist()
    }

    public func restoreDislikes() async {
        await ensureLoaded()
        guard !dislikedSongSet.isEmpty || !dislikedArtistSet.isEmpty else { return }
        dislikedSongSet.removeAll()
        dislikedArtistSet.removeAll()
        await persist()
    }

    public func dislikedCount() async -> Int {
        await ensureLoaded()
        return dislikedSongSet.count
    }

    // MARK: - 懒加载（读坏 → 空 + 诊断，不崩）

    private func ensureLoaded() async {
        guard !loaded else { return }
        let outcome = await store.load(State.self, from: path)
        guard !loaded else { return }
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            apply(stored)
        case .empty:
            reset()
        case .unrecoverable(let failure):
            reset()
            diagnostics?.record("heartbeat-state-unreadable:\(failure)", level: .warning)
        }
        loaded = true
    }

    private func apply(_ stored: State) {
        events = Array(stored.events.suffix(HeartbeatPolicies.maxPlayEvents))
        dislikedSongSet = Set(stored.dislikedSongs)
        dislikedArtistSet = Set(stored.dislikedArtists.filter { !$0.isEmpty })
    }

    private func reset() {
        events = []
        dislikedSongSet = []
        dislikedArtistSet = []
    }

    // MARK: - 落盘（唯一路径 `JSONFileStore`；失败只记诊断，不抛不崩）

    private func persist() async {
        let payload = State(
            events: events,
            dislikedSongs: dislikedSongSet.sorted { $0.key < $1.key },
            dislikedArtists: dislikedArtistSet.sorted()
        )
        do {
            try await store.save(payload, to: path)
        } catch let failure {
            diagnostics?.record("heartbeat-state-save-failed:\(failure)", level: .error)
        }
    }
}
