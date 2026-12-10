import Foundation











struct PlaybackSnapshot: Codable {


    let song: Song


    let songs: [Song]


    let positionSec: Double


    let durationSec: Double

    let savedAt: Date


    let finished: Bool


    var effectiveQueue: [Song] { songs.isEmpty ? [song] : songs }


    var canResume: Bool {
        guard !finished else { return false }
        return PlaybackRestoreRules.shouldResume(positionSec: positionSec,
                                                 durationSec: durationSec)
    }
}





@MainActor
final class PlaybackSnapshotStore {

    static let shared = PlaybackSnapshotStore()

    static let key = "last_playback_snapshot_v1"


    private static let minInterval: TimeInterval = 10

    private let defaults = UserDefaults.standard
    private var lastWrite: Date = .distantPast
    private var lastSongID: String?

    private init() {}

    func save(_ snapshot: PlaybackSnapshot, force: Bool = false) {


        let songChanged = snapshot.song.id != lastSongID
        guard force || songChanged || Date().timeIntervalSince(lastWrite) >= Self.minInterval else {
            return
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        lastWrite = Date()
        lastSongID = snapshot.song.id
        defaults.set(data, forKey: Self.key)
    }

    func load() -> PlaybackSnapshot? {
        guard let data = defaults.data(forKey: Self.key),
              let snapshot = try? JSONDecoder().decode(PlaybackSnapshot.self, from: data) else {
            return nil
        }
        return snapshot
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
        lastWrite = .distantPast
        lastSongID = nil
    }
}
