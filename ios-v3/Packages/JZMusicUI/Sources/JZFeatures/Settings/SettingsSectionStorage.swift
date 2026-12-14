import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
struct SettingsStorageSection: View {
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
    }

    var body: some View {
        SettingsGroup(title: "存储", identifier: "settings.section.storage") {
            SettingsRow {
                Toggle("iCloud 备份", isOn: Binding(
                    get: { model.iCloudBackup },
                    set: { enabled in Task { await model.setICloudBackup(enabled) } }
                ))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .tint(Palette.accent)
                .accessibilityIdentifier("settings.icloudBackup")
            }
            SettingsDivider()
            SettingsRow {
                Text(backupConsequence)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.icloudBackup.note")
            }
            SettingsDivider()
            SettingsRow {
                Text(backupReadbackText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.backupReadback")
            }
            SettingsDivider()
            SettingsButtonRow(
                title: "导出收藏数据（排查用）",
                systemImage: "square.and.arrow.up",
                identifier: "settings.exportFavorites"
            ) {
                Task { await model.exportFavorites() }
            }
            if let note = model.exportNote {
                SettingsDivider()
                SettingsRow {
                    Text(note)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("settings.exportNote")
                }
            }
        }
    }

    private var backupConsequence: String {
        if model.iCloudBackup {
            return "已开启：下载与导入的音乐会随 iCloud 备份，换机或重装能恢复，但会占用 iCloud 空间。"
        }
        return "已关闭（默认）：不占 iCloud、不拖慢备份；重装 App 或换机会丢本地文件，在线收藏与歌单不受影响。"
    }

    private var backupReadbackText: String {
        switch model.backupReadback {
        case .some(true): return "当前状态：下载与导入的音乐不随 iCloud 备份"
        case .some(false): return "当前状态：下载与导入的音乐随 iCloud 备份"
        case .none: return "当前状态：尚未生效"
        }
    }
}

@MainActor
struct SettingsPlaylistSection: View {
    var body: some View {
        SettingsGroup(title: "歌单", identifier: "settings.section.playlist") {
            SettingsRow {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("导入歌单")
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                    Text("歌单导入功能上线后可用")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("settings.playlistNote")
                }
            }
        }
    }
}

@MainActor
struct SettingsLyricsSection: View {
    private let model: SettingsModel
    private let onClear: () -> Void

    init(model: SettingsModel, onClear: @escaping () -> Void) {
        self.model = model
        self.onClear = onClear
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SettingsGroup(title: "歌词", identifier: "settings.section.lyrics") {
                SettingsSegmentedRow(
                    title: "歌词字号",
                    pickerIdentifier: "settings.lyricFont",
                    selection: Binding(get: { model.lyricFont }, set: { model.setLyricFont($0) }),
                    options: LyricFontChoice.allCases.map { choice in
                        (value: choice, title: choice.label,
                         identifier: "settings.lyricFont.\(choice.rawValue)")
                    }
                )
                SettingsDivider()
                SettingsLimitRow(
                    title: "可缓存歌曲数量",
                    valueText: "\(model.lyricsCacheLimit) 首",
                    valueIdentifier: "settings.lyrics.limitValue",
                    stepperIdentifier: "settings.lyrics.limit",
                    value: Binding(get: { model.lyricsCacheLimit },
                                   set: { model.setLyricsCacheLimit($0) }),
                    range: SettingsPolicies.lyricsCacheLimitRange,
                    step: SettingsPolicies.lyricsCacheLimitStep
                )
                SettingsDivider()
                SettingsRow {
                    HStack(spacing: Spacing.s) {
                        Text("已缓存 \(model.lyricsCacheCount) 首")
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                            .accessibilityIdentifier("settings.lyrics.count")
                        Spacer(minLength: Spacing.s)
                        SettingsCapsuleButton(
                            title: "清空歌词缓存",
                            identifier: "settings.lyrics.clear",
                            action: onClear
                        )
                    }
                }
            }
            SettingsNote("歌词缓存最多留这么多首，超出后先丢最旧的。", identifier: "settings.lyrics.note")
        }
    }
}

@MainActor
struct SettingsPlaybackCacheSection: View {
    private let model: SettingsModel
    private let onClear: () -> Void

    init(model: SettingsModel, onClear: @escaping () -> Void) {
        self.model = model
        self.onClear = onClear
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SettingsGroup(title: "播放缓存", identifier: "settings.section.playbackCache") {
                SettingsLimitRow(
                    title: "可缓存歌曲数量",
                    valueText: "\(model.playbackCacheLimit) 首",
                    valueIdentifier: "settings.playbackCache.limitValue",
                    stepperIdentifier: "settings.playbackCache.limit",
                    value: Binding(get: { model.playbackCacheLimit },
                                   set: { model.setPlaybackCacheLimit($0) }),
                    range: SettingsPolicies.playbackCacheLimitRange,
                    step: SettingsPolicies.playbackCacheLimitStep
                )
                SettingsDivider()
                SettingsRow {
                    HStack(spacing: Spacing.s) {
                        Text("已缓存 \(model.playbackCacheUsage.count) 首 · \(ByteText.megabytes(model.playbackCacheUsage.bytes))")
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                            .accessibilityIdentifier("settings.playbackCache.usage")
                        Spacer(minLength: Spacing.s)
                        SettingsCapsuleButton(
                            title: "清空播放缓存",
                            identifier: "settings.playbackCache.clear",
                            action: onClear
                        )
                    }
                }
            }
            SettingsNote("听过的歌整首留在本地，再听直接本地播放，断网也能听；满了挤掉最早缓存的那首。",
                         identifier: "settings.playbackCache.note")
        }
    }
}
