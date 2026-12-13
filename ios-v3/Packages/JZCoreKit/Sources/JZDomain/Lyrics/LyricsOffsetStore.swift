import Foundation
import JZCore

/// 单曲歌词偏移（FR-LYR-005）：存在设置里的 intMap，换歌不串、默认 0。
public actor LyricsOffsetStore: LyricsOffsetStoring {
    private let settings: SettingsStore

    public init(settings: SettingsStore) {
        self.settings = settings
    }

    public func offset(for track: TrackID) async -> LyricsOffset {
        let map = settings.intMap(.lyricOffsetBySong)
        return LyricsOffset(milliseconds: map[track.key] ?? 0)
    }

    public func setOffset(_ offset: LyricsOffset, for track: TrackID) async {
        var map = settings.intMap(.lyricOffsetBySong)
        if offset.milliseconds == 0 {
            map.removeValue(forKey: track.key)
        } else {
            map[track.key] = offset.milliseconds
        }
        settings.set(.lyricOffsetBySong, .intMap(map))
    }

    public func clearAll() async {
        settings.set(.lyricOffsetBySong, .intMap([:]))
    }
}
