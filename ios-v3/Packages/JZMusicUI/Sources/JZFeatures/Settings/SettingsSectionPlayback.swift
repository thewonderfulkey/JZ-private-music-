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
        SettingsGroup(title: "外观", identifier: "settings.section.appearance") {
            SettingsSegmentedRow(
                title: "外观",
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

@MainActor
struct SettingsPlaySection: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel

    init(model: SettingsModel, diagnostics: PlaybackDiagnosticsModel) {
        self.model = model
        self.diagnostics = diagnostics
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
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
                SettingsNavigationRow(
                    title: "播放诊断",
                    value: "最近 \(DiagnosticsPolicy.bufferEntries) 条",
                    identifier: "settings.diagnostics"
                ) {
                    PlaybackDiagnosticsScreen(model: diagnostics)
                }
            }
            SettingsNote("连上车载蓝牙或车机后自动开始放：上次没播完的续播，没有就放热门歌单。App 被系统杀掉后需先打开一次。",
                         identifier: "settings.carAutoPlay.note")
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
        VStack(alignment: .leading, spacing: Spacing.s) {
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
                SettingsRow {
                    Button {
                        Task { await model.restoreHeartbeatDislikes() }
                    } label: {
                        Text(HeartbeatCopy.settingsRestoreButton)
                            .font(Typography.body)
                            .foregroundStyle(model.heartbeatDislikedCount == 0
                                             ? Palette.secondaryText : Palette.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.heartbeatDislikedCount == 0)
                    .accessibilityIdentifier("settings.heartbeat.restore")
                }
            }
            SettingsNote(HeartbeatCopy.settingsNote, identifier: "settings.heartbeat.note")
        }
    }
}

@MainActor
struct SettingsRecognizeSection: View {
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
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
            }
            SettingsNote("识曲时按所选时长聆听，改完立即生效。", identifier: "settings.recognize.note")
        }
    }
}
