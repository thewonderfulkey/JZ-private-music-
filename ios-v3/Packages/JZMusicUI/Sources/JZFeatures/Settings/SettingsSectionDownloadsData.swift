import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
struct SettingsDownloadsSection: View {
    private let model: SettingsModel
    private let downloads: DownloadModel
    private let onSaveLocation: () -> Void

    init(model: SettingsModel, downloads: DownloadModel, onSaveLocation: @escaping () -> Void) {
        self.model = model
        self.downloads = downloads
        self.onSaveLocation = onSaveLocation
    }

    var body: some View {
        SettingsGroup(title: "下载", identifier: "settings.section.downloads") {
            SettingsRow {
                Toggle("仅 Wi-Fi 下载", isOn: Binding(
                    get: { model.wifiOnlyDownload },
                    set: { model.setWifiOnlyDownload($0) }
                ))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .tint(Palette.accent)
                .accessibilityIdentifier("settings.wifiOnlyDownload")
            }
            SettingsDivider()
            SettingsRow {
                Toggle("后台下载", isOn: Binding(
                    get: { model.backgroundDownload },
                    set: { model.setBackgroundDownload($0) }
                ))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .tint(Palette.accent)
                .accessibilityIdentifier("settings.backgroundDownload")
            }
            SettingsDivider()
            SettingsRow {
                Toggle(DownloadNotificationCopy.title, isOn: Binding(
                    get: { model.downloadNotifications },
                    set: { enabled in Task { await model.setDownloadNotifications(enabled) } }
                ))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .tint(Palette.accent)
                .accessibilityIdentifier("settings.downloadNotifications")
            }
            SettingsDivider()
            SettingsRow {
                Text(notificationNote)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.downloadNotifications.note")
            }
            SettingsDivider()
            SettingsRow {
                Text("已下载 \(downloads.completedCount) 首")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .monospacedDigit()
                    .accessibilityIdentifier("settings.downloadedCount")
            }
            SettingsDivider()
            saveLocationButton
        }
    }

    private var saveLocationButton: some View {
        Button(action: onSaveLocation) {
            HStack(spacing: Spacing.s) {
                Text("保存位置")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                Text(saveLocationText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.right")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityHint("选择下载保存的文件夹")
        .accessibilityIdentifier("settings.saveLocation")
    }

    private var saveLocationText: String {
        // M8-6 T4：保存位置 breadcrumb 单一生成器（与下载页头部/保存位置弹层同源；不再拼两份路径）。
        DownloadBreadcrumb.text(for: downloads.saveLocation)
    }

    /// 被系统权限拦下时显示提示（引导去系统设置）；否则显示静态说明。
    private var notificationNote: String {
        model.downloadNotificationNotice ?? DownloadNotificationCopy.detail
    }
}

@MainActor
struct SettingsDataSection: View {
    private let model: SettingsModel
    private let onClear: (SettingsClearAction) -> Void

    init(model: SettingsModel, onClear: @escaping (SettingsClearAction) -> Void) {
        self.model = model
        self.onClear = onClear
    }

    var body: some View {
        SettingsGroup(title: "数据", identifier: "settings.section.data") {
            dataRow(
                title: "搜索历史",
                countText: "\(model.dataSearchCount) 条",
                countIdentifier: "settings.data.searchCount",
                clearIdentifier: "settings.data.clearSearch"
            ) {
                onClear(.searchHistory(count: model.dataSearchCount))
            }
            SettingsDivider()
            dataRow(
                title: "最近播放",
                countText: "\(model.dataRecentCount) 首",
                countIdentifier: "settings.data.recentCount",
                clearIdentifier: "settings.data.clearRecent"
            ) {
                onClear(.recentPlays(count: model.dataRecentCount))
            }
            SettingsDivider()
            dataRow(
                title: "识曲历史",
                countText: "\(model.dataRecognizeCount) 首",
                countIdentifier: "settings.data.recognizeCount",
                clearIdentifier: "settings.data.clearRecognize"
            ) {
                onClear(.recognizeHistory(count: model.dataRecognizeCount))
            }
            SettingsDivider()
            SettingsNote("清空后不可恢复。", identifier: "settings.data.note")
        }
    }

    private func dataRow(title: String,
                         countText: String,
                         countIdentifier: String,
                         clearIdentifier: String,
                         onClear: @escaping () -> Void) -> some View {
        SettingsRow {
            HStack(spacing: Spacing.s) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                Text(countText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .accessibilityIdentifier(countIdentifier)
                SettingsCapsuleButton(title: "清空", identifier: clearIdentifier, action: onClear)
            }
        }
    }
}

@MainActor
struct SettingsAboutSection: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel

    init(model: SettingsModel, diagnostics: PlaybackDiagnosticsModel) {
        self.model = model
        self.diagnostics = diagnostics
    }

    var body: some View {
        SettingsGroup(title: "关于", identifier: "settings.section.about") {
            SettingsNavigationRow(
                title: "关于 JZ 音乐",
                hint: "查看版本、数据保留与反馈方式",
                identifier: "settings.about"
            ) {
                AboutScreen(model: model, diagnostics: diagnostics)
            }
        }
    }
}
