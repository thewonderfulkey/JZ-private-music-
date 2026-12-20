import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 播放诊断页（U66：v3 新页，B 结构保持 + 套旧版/全站视觉：大标题 34、纸底、卡片、等宽数字）。
/// 标识不变：`screen.playbackDiagnostics` 仍在说明文案上；`diagnostics.*` 全部保留。
/// 导航栏只留返回（大标题在页面内 34，与设置/关于/识曲一致），避免与页内标题重复。
@MainActor
public struct PlaybackDiagnosticsScreen: View {
    private let model: PlaybackDiagnosticsModel

    public init(model: PlaybackDiagnosticsModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text("播放诊断")
                    .font(Typography.pageTitle)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen.playbackDiagnostics.title")
                summaryCard
                entriesSection
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("播放诊断")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Color.clear
                    .frame(width: Spacing.xs, height: Spacing.xs)
                    .accessibilityHidden(true)
            }
        }
        .task { await model.refresh() }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("记录最近 \(DiagnosticsPolicy.bufferEntries) 条：放歌、切歌、取源与启动阶段，每条带时间戳和当时的状态。")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("screen.playbackDiagnostics")
            Text("记录条数 \(model.entryCount) 条")
                .font(Typography.body)
                .monospacedDigit()
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("diagnostics.count")
            Text("上次启动停在：\(model.lastLaunchText)")
                .font(Typography.body)
                .monospacedDigit()
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("diagnostics.lastLaunch")
            copyButton
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
    }

    private var copyButton: some View {
        // U12：44pt 高命中区；图标纯装饰隐藏，标签由按钮文字承担（复制全部 / 已复制）。
        Button {
            Task { await model.copyAll() }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: model.copied ? "checkmark" : "doc.on.doc")
                    .accessibilityHidden(true)
                Text(model.copied ? "已复制" : "复制全部")
            }
            .font(Typography.body)
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: DiagnosticsMetrics.actionHitHeight)
            .background(Palette.accentFill)
            .clipShape(Capsule())
            .contentShape(Capsule())
            .opacity(model.entries.isEmpty ? 0.4 : 1)
        }
        .buttonStyle(.jzPress)
        .disabled(model.entries.isEmpty)
        .accessibilityHint("把全部记录复制到剪贴板")
        .accessibilityIdentifier("diagnostics.copy")
    }

    private var entriesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("最近记录（新的在上）")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("diagnostics.section.entries")
            if model.entries.isEmpty {
                emptyState
            } else {
                entryList
            }
        }
    }

    private var emptyState: some View {
        Text("还没有记录。放一首歌、切几次歌，再回来看。")
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .accessibilityIdentifier("diagnostics.empty")
    }

    private var entryList: some View {
        LazyVStack(alignment: .leading, spacing: Spacing.s) {
            ForEach(Array(model.entries.indices.reversed()), id: \.self) { index in
                Text(PlaybackDiagnosticsModel.line(model.entries[index]))
                    .font(Typography.caption.monospaced())
                    .foregroundStyle(Palette.primaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Spacing.m)
                    .background(Palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                    .accessibilityIdentifier("diagnostics.entry")
            }
        }
    }
}

/// 播放诊断页尺寸常量（U12：主操作 44pt 高；旧版弹层主按钮同高）。
private enum DiagnosticsMetrics {
    static let actionHitHeight: CGFloat = 44
}
