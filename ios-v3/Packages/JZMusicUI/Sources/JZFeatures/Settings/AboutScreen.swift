import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 关于页（FR-MULTI-002/006、FR-SET-011、FR-DATA-007）。
/// 结构顺序（M8-S1 K11）：身份 → 数据在哪 → 续签与更新 → 数据保留规则 → 诊断与反馈 → 版权。
/// 文案只引用 `AboutCopy`/`FailureCopy`（G15）；颜色/字号只用 `Palette`/`Typography`/`Spacing`/`Radius`（G12）。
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
                dataSection
                renewalSection
                retentionSection
                feedbackSection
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

    // MARK: - 1. 身份（版本/构建号）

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
                .accessibilityHidden(true)
            Text("JZ 音乐")
                .font(Typography.pageTitle)
                .foregroundStyle(Palette.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("screen.about")
            Text("版本 \(model.appVersion.display)")
                .font(Typography.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("about.version")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.s)
    }

    // MARK: - 2. 数据在哪

    private var dataSection: some View {
        cardSection(title: AboutCopy.sectionData, identifier: "about.section.data") {
            Text(AboutCopy.dataLocation)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("about.data.location")
        }
    }

    // MARK: - 3. 续签与更新

    private var renewalSection: some View {
        cardSection(title: AboutCopy.sectionRenewal, identifier: "about.section.renewal") {
            bulletLine(AboutCopy.renewalExpiry, identifier: "about.renewal.expiry")
            bulletLine(AboutCopy.renewalUpdate, identifier: "about.renewal.update")
        }
    }

    // MARK: - 4. 数据保留规则

    private var retentionSection: some View {
        cardSection(title: AboutCopy.sectionRetention, identifier: "about.section.retention") {
            bulletLine(AboutCopy.retentionInstall, identifier: "about.retention.install")
            bulletLine(AboutCopy.retentionUninstall, identifier: "about.retention.uninstall")
            bulletLine(AboutCopy.retentionLocal, identifier: "about.retention.local")
        }
    }

    // MARK: - 5. 诊断与反馈（导出诊断 CTA + 结果；与其它节共用 cardSection 卡片版式）

    private var feedbackSection: some View {
        cardSection(title: AboutCopy.sectionFeedback, identifier: "about.section.feedback") {
            diagnosticsBlock
            feedbackBlock
        }
    }

    private var diagnosticsBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(AboutCopy.sectionDiagnostics)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("about.section.diagnostics")
            Text("诊断记录 \(diagnostics.entryCount) 条")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .monospacedDigit()
                .accessibilityIdentifier("about.diagnostics")
            Text(AboutCopy.diagnosticsHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var feedbackBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(AboutCopy.feedback)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("about.feedback")
            Text(AboutCopy.exportHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("about.exportHint")
            exportButton
            exportResult
        }
    }

    private var exportButton: some View {
        // U12：整宽主按钮 44pt 高（旧版弹层主按钮 44）；图标纯装饰隐藏，标签由按钮文字承担。
        Button {
            Task { await model.exportDiagnostics() }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "square.and.arrow.up")
                    .font(Typography.body)
                    .accessibilityHidden(true)
                Text(AboutCopy.exportButtonTitle)
                    .font(Typography.body)
            }
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: .infinity, minHeight: AboutMetrics.actionHitHeight)
            .background(Palette.accentFill)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .disabled(model.isExportingDiagnostics)
        .accessibilityHint("生成诊断文件并显示保存位置")
        .accessibilityIdentifier("about.exportDiagnostics")
    }

    @ViewBuilder
    private var exportResult: some View {
        if let note = model.diagnosticsExportNote, !note.isEmpty {
            Text(note)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("about.exportDiagnostics.result")
        }
    }

    // MARK: - 6. 版权

    private var copyright: some View {
        Text(AboutCopy.copyright)
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("about.copyright")
    }

    // MARK: - 版式

    private func cardSection<Content: View>(title: String, identifier: String,
                                            @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier)
            VStack(alignment: .leading, spacing: Spacing.m) {
                content()
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }
    }

    private func bulletLine(_ text: String, identifier: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Circle()
                .fill(Palette.accent)
                .frame(width: 6, height: 6)
                .padding(.top, 6)
                .accessibilityHidden(true)
            Text(text)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// 关于页尺寸常量（U12：主操作 44pt 高；旧版弹层主按钮同高）。
private enum AboutMetrics {
    static let actionHitHeight: CGFloat = 44
}
