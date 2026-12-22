import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
struct SettingsAppearanceSection: View {
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
    }

    var body: some View {
        // PM S2：分组标题「外观」与行内标签不再重复；行内称「主题」（标识与选项不变）。
        SettingsGroup(title: "外观", identifier: "settings.section.appearance") {
            SettingsSegmentedRow(
                title: "主题",
                pickerIdentifier: "settings.appearance",
                selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) }),
                options: AppearanceMode.allCases.map { mode in
                    (value: mode, title: mode.settingsLabel,
                     identifier: "settings.appearance.\(mode.rawValue)")
                }
            )
        }
    }
}

/// U65：说明文字按旧版 Form 口径放回分组卡片内（说明紧跟它解释的那一行）。
@MainActor
struct SettingsPlaySection: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel

    init(model: SettingsModel, diagnostics: PlaybackDiagnosticsModel) {
        self.model = model
        self.diagnostics = diagnostics
    }

    var body: some View {
        SettingsGroup(title: "播放", identifier: "settings.section.play") {
            SettingsRow {
                Toggle("车载自动播放", isOn: Binding(
                    get: { model.carAutoPlay },
                    set: { model.setCarAutoPlay($0) }
                ))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .tint(Palette.accent)
                .accessibilityIdentifier("settings.carAutoPlay")
            }
            SettingsDivider()
            SettingsNote("连上车载蓝牙或车机后自动开始放：上次没播完的续播，没有就放热门歌单。App 被系统杀掉后需先打开一次。",
                         identifier: "settings.carAutoPlay.note")
            SettingsDivider()
            SettingsNavigationRow(
                title: "播放诊断",
                value: "最近 \(DiagnosticsPolicy.bufferEntries) 条",
                hint: "查看最近记录并可复制",
                identifier: "settings.diagnostics"
            ) {
                PlaybackDiagnosticsScreen(model: diagnostics)
            }
            SettingsDivider()
            SettingsNote("在线播放固定「高品 320k（必要时无损）」，无损只用于下载。",
                         identifier: "settings.play.note")
        }
    }
}

@MainActor
struct SettingsHeartbeatSection: View {
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
    }

    var body: some View {
        SettingsGroup(title: HeartbeatCopy.settingsGroupTitle,
                      identifier: "settings.section.heartbeat") {
            SettingsRow {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack(spacing: Spacing.s) {
                        Text("熟悉度")
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                        Spacer(minLength: Spacing.s)
                        Text(model.heartbeatFamiliarityText)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .accessibilityIdentifier("settings.heartbeat.familiarity")
                    }
                    Slider(
                        value: Binding(get: { model.heartbeatOldShare },
                                       set: { model.setHeartbeatOldShare($0) }),
                        in: SettingsPolicies.heartbeatOldShareRange,
                        step: SettingsPolicies.heartbeatOldShareStep
                    )
                    .tint(Palette.accent)
                    .accessibilityLabel(Text("熟悉度"))
                    .accessibilityValue(Text(model.heartbeatFamiliarityText))
                    .accessibilityIdentifier("settings.heartbeat.slider")
                }
            }
            SettingsDivider()
            SettingsNote(HeartbeatCopy.settingsNote, identifier: "settings.heartbeat.note")
            SettingsDivider()
            SettingsRow {
                HStack(spacing: Spacing.s) {
                    Text(HeartbeatCopy.settingsDislikedLabel)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                    Spacer(minLength: Spacing.s)
                    Text(HeartbeatCopy.settingsDislikedCount(model.heartbeatDislikedCount))
                        .font(Typography.body)
                        .foregroundStyle(Palette.secondaryText)
                        .monospacedDigit()
                        .accessibilityIdentifier("settings.heartbeat.dislikedCount")
                }
            }
            SettingsDivider()
            restoreButton
        }
    }

    /// U12：内边距放进按钮标签 → 整行 46pt 高可点（视觉与其它 `SettingsRow` 一致，不改行高）。
    private var restoreButton: some View {
        Button {
            Task { await model.restoreHeartbeatDislikes() }
        } label: {
            Text(HeartbeatCopy.settingsRestoreButton)
                .font(Typography.body)
                .foregroundStyle(model.heartbeatDislikedCount == 0
                                 ? Palette.secondaryText : Palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.m)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .disabled(model.heartbeatDislikedCount == 0)
        .accessibilityHint("把不感兴趣的歌恢复到推荐里")
        .accessibilityIdentifier("settings.heartbeat.restore")
    }
}

@MainActor
struct SettingsRecognizeSection: View {
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
    }

    var body: some View {
        SettingsGroup(title: "识曲", identifier: "settings.section.recognize") {
            SettingsSegmentedRow(
                title: "聆听时长",
                pickerIdentifier: "settings.recognize",
                selection: Binding(get: { model.recognizeSeconds },
                                   set: { model.setRecognizeSeconds($0) }),
                options: SettingsPolicies.recognizeSecondsChoices.map { seconds in
                    (value: seconds, title: "\(seconds) 秒",
                     identifier: "settings.recognize.\(seconds)")
                }
            )
            SettingsDivider()
            SettingsNote("识曲时按所选时长聆听，改完立即生效。", identifier: "settings.recognize.note")
        }
    }
}
