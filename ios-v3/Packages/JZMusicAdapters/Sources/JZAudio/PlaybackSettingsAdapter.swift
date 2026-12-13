import Foundation
import JZCore
import JZDomain

/// 播放模式持久化（FR-PLAY-002）：设置键 `.playMode` 是唯一真值源。
public struct PlaybackSettingsAdapter: PlaybackSettingsReading {
    private let settings: SettingsStore
    private let diagnostics: (any DiagnosticsPort)?

    public init(settings: SettingsStore, diagnostics: (any DiagnosticsPort)? = nil) {
        self.settings = settings
        self.diagnostics = diagnostics
    }

    public func playbackMode() async -> PlaybackMode {
        PlaybackModeCoding.mode(from: settings.string(.playMode))
    }

    public func savePlaybackMode(_ mode: PlaybackMode) async {
        settings.set(.playMode, .string(PlaybackModeCoding.settingValue(for: mode)))
        do {
            try await settings.flush()
        } catch {
            diagnostics?.record("playback-mode-save-failed:\(error)", level: .warning)
        }
    }
}

/// `SettingsPolicies.playModes` 与 `PlaybackMode.allCases` 按位置一一对应（顺序由 Policies 统一）。
private enum PlaybackModeCoding {
    static func mode(from raw: String) -> PlaybackMode {
        if let index = SettingsPolicies.playModes.firstIndex(of: raw),
           index < PlaybackMode.allCases.count {
            return PlaybackMode.allCases[index]
        }
        let fallback = SettingsPolicies.playModes.firstIndex(of: SettingsPolicies.defaultPlayMode) ?? 0
        return PlaybackMode.allCases[min(fallback, PlaybackMode.allCases.count - 1)]
    }

    static func settingValue(for mode: PlaybackMode) -> String {
        guard let index = PlaybackMode.allCases.firstIndex(of: mode),
              index < SettingsPolicies.playModes.count else {
            return SettingsPolicies.defaultPlayMode
        }
        return SettingsPolicies.playModes[index]
    }
}
