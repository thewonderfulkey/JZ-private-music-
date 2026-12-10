import Foundation
import Observation
import SwiftUI
















@Observable
final class SettingsStore {



    static let shared = SettingsStore()


    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .system: return "跟随系统"
            case .light: return "浅色"
            case .dark: return "深色"
            }
        }
        var colorScheme: ColorScheme? {
            switch self {
            case .system: return nil
            case .light: return .light
            case .dark: return .dark
            }
        }
    }


    enum LyricFontScale: String, CaseIterable, Identifiable {
        case system, large, extraLarge
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .system: return "跟随系统"
            case .large: return "大"
            case .extraLarge: return "特大"
            }
        }
        var dynamicTypeSize: DynamicTypeSize? {
            switch self {
            case .system: return nil
            case .large: return .xxLarge
            case .extraLarge: return .accessibility1
            }
        }
    }

    private enum Key {
        static let appearance = "appearance"
        static let lyricFont = "lyrics_font"
        static let recognizeSeconds = "rec_seconds"
        static let wifiOnlyDownload = "wifi_only"
        static let backgroundDownload = "bg_download"

        static let iCloudBackup = "icloud_backup"
        static let lyricOffsetPerSong = "lyric_offset_by_song"

        static let lyricsCacheLimit = LyricsCacheRules.key

        static let playbackCacheLimit = PlaybackCacheRules.key

        static let carAutoPlay = "car_auto_play"

        static let heartbeatOldShare = "heartbeat_old_share"


        static let downloadBookmark = DownloadLocation.bookmarkKey
        static let downloadFolderName = DownloadLocation.folderNameKey
    }

    private let defaults = UserDefaults.standard

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }

    var lyricFontScale: LyricFontScale {
        didSet { defaults.set(lyricFontScale.rawValue, forKey: Key.lyricFont) }
    }


    var recognizeSeconds: Int {
        didSet { defaults.set(recognizeSeconds, forKey: Key.recognizeSeconds) }
    }

    var wifiOnlyDownload: Bool {
        didSet { defaults.set(wifiOnlyDownload, forKey: Key.wifiOnlyDownload) }
    }

    var backgroundDownload: Bool {
        didSet { defaults.set(backgroundDownload, forKey: Key.backgroundDownload) }
    }


    var iCloudBackup: Bool {
        didSet {
            defaults.set(iCloudBackup, forKey: Key.iCloudBackup)
            DownloadLocation.applyBackupExclusion(!iCloudBackup)
        }
    }



    var lyricsCacheLimit: Int {
        didSet {
            let clamped = LyricsCacheRules.clamp(lyricsCacheLimit)
            if clamped != lyricsCacheLimit { lyricsCacheLimit = clamped }
            defaults.set(clamped, forKey: Key.lyricsCacheLimit)
        }
    }







    var playbackCacheLimit: Int {
        didSet {
            let clamped = PlaybackCacheRules.clampLimit(playbackCacheLimit)
            if clamped != playbackCacheLimit { playbackCacheLimit = clamped }
            defaults.set(clamped, forKey: Key.playbackCacheLimit)
            PlaybackCache.shared.setLimit(clamped)
        }
    }





    var carAutoPlay: Bool {
        didSet { defaults.set(carAutoPlay, forKey: Key.carAutoPlay) }
    }





    var heartbeatOldShare: Double {
        didSet {
            let clamped = HeartbeatRules.clampOldShare(heartbeatOldShare)
            if clamped != heartbeatOldShare { heartbeatOldShare = clamped }
            defaults.set(clamped, forKey: Key.heartbeatOldShare)
        }
    }


    var downloadFolderBookmark: Data? {
        didSet {
            if let data = downloadFolderBookmark {
                defaults.set(data, forKey: Key.downloadBookmark)
            } else {
                defaults.removeObject(forKey: Key.downloadBookmark)
            }
        }
    }


    var downloadFolderName: String? {
        didSet {
            if let name = downloadFolderName {
                defaults.set(name, forKey: Key.downloadFolderName)
            } else {
                defaults.removeObject(forKey: Key.downloadFolderName)
            }
        }
    }





    private(set) var lyricOffsetBySong: [String: Int] {
        didSet {
            defaults.set(lyricOffsetBySong, forKey: Key.lyricOffsetPerSong)
        }
    }


    static func clampOffset(_ value: Int) -> Int { LyricOffsetRules.clamp(value) }




    func offsetMs(forSong songID: String?) -> Int {
        LyricOffsetRules.effective(global: 0,
                                   perSong: lyricOffsetBySong,
                                   songID: songID)
    }


    func adjustOffset(byMs delta: Int, forSong songID: String?) {
        let next = LyricOffsetRules.adjusted(global: 0,
                                             perSong: lyricOffsetBySong,
                                             songID: songID,
                                             byMs: delta)
        setOffset(next, forSong: songID)
    }


    func resetOffset(forSong songID: String?) {
        setOffset(0, forSong: songID)
    }


    func setOffset(_ value: Int, forSong songID: String?) {
        guard let songID else { return }
        lyricOffsetBySong[songID] = Self.clampOffset(value)
    }


    var songOffsetCount: Int { lyricOffsetBySong.count }

    init() {
        let d = UserDefaults.standard
        appearance = Appearance(rawValue: d.string(forKey: Key.appearance) ?? "system") ?? .system
        lyricFontScale = LyricFontScale(rawValue: d.string(forKey: Key.lyricFont) ?? "system") ?? .system
        let seconds = d.integer(forKey: Key.recognizeSeconds)
        recognizeSeconds = [12, 15, 20].contains(seconds) ? seconds : 12
        wifiOnlyDownload = d.object(forKey: Key.wifiOnlyDownload) as? Bool ?? true
        backgroundDownload = d.object(forKey: Key.backgroundDownload) as? Bool ?? true
        iCloudBackup = d.object(forKey: Key.iCloudBackup) as? Bool ?? false

        let savedLimit = d.integer(forKey: Key.lyricsCacheLimit)
        lyricsCacheLimit = savedLimit > 0 ? LyricsCacheRules.clamp(savedLimit)
                                          : LyricsCacheRules.defaultLimit

        let savedPlaybackCache = d.object(forKey: Key.playbackCacheLimit) as? Int
        playbackCacheLimit = PlaybackCacheRules.clampLimit(savedPlaybackCache
                                                           ?? PlaybackCacheRules.defaultLimit)

        carAutoPlay = d.object(forKey: Key.carAutoPlay) as? Bool ?? true

        let savedShare = d.object(forKey: Key.heartbeatOldShare) as? Double
        heartbeatOldShare = savedShare.map(HeartbeatRules.clampOldShare)
            ?? HeartbeatRules.defaultOldShare

        downloadFolderBookmark = d.data(forKey: Key.downloadBookmark)
        downloadFolderName = d.string(forKey: Key.downloadFolderName)

        let perSong = d.dictionary(forKey: Key.lyricOffsetPerSong) as? [String: Int] ?? [:]
        lyricOffsetBySong = perSong.mapValues { Self.clampOffset($0) }
    }
}
