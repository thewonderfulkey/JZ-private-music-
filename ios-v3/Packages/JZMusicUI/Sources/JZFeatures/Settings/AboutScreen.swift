import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct AboutScreen: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel

    public init(model: SettingsModel, diagnostics: PlaybackDiagnosticsModel) {
        self.model = model
        self.diagnostics = diagnostics
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                identity
                retentionSection
                diagnosticsSection
                copyright
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.l)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.refresh()
            await diagnostics.refresh()
        }
    }

    private var identity: some View {
        VStack(spacing: Spacing.s) {
            RoundedRectangle(cornerRadius: Radius.card)
                .fill(Palette.accentFill)
                .frame(width: 72, height: 72)
                .overlay {
                    Image(systemName: "music.note")
                        .font(Typography.largeSymbol)
                        .foregroundStyle(Palette.onAccent)
                }
            Text("JZ 音乐")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("screen.about")
            Text("版本 \(model.appVersion.display)")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("about.version")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.s)
    }

    private var retentionSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("数据保留规则")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("about.section.retention")
            VStack(alignment: .leading, spacing: Spacing.m) {
                retentionLine("覆盖安装（同一个 Apple ID、同一个签名工具）：数据保留。",
                              identifier: "about.retention.install")
                retentionLine("卸载 App、换签名身份或换新机：本地文件会丢。",
                              identifier: "about.retention.uninstall")
                retentionLine("不做备份同步，数据只在本机。",
                              identifier: "about.retention.local")
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }
    }

    private func retentionLine(_ text: String, identifier: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Circle()
                .fill(Palette.accent)
                .frame(width: 6, height: 6)
                .padding(.top, 6)
            Text(text)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        }
    }

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("诊断")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("about.section.diagnostics")
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("诊断记录 \(diagnostics.entryCount) 条")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("about.diagnostics")
                Text("在「播放 → 播放诊断」里查看和复制最近记录。")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }
    }

    private var copyright: some View {
        Text("音乐与歌词来自第三方公开接口（QQ 音乐 / 网易云 / 酷我 / 酷狗），仅供个人使用；版权归各平台所有。")
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("about.copyright")
    }
}
