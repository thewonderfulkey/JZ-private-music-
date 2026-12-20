import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct PlaybackDiagnosticsScreen: View {
    private let model: PlaybackDiagnosticsModel

    public init(model: PlaybackDiagnosticsModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                summaryCard
                entriesSection
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.l)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("播放诊断")
        .navigationBarTitleDisplayMode(.inline)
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
        Button {
            Task { await model.copyAll() }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: model.copied ? "checkmark" : "doc.on.doc")
                Text(model.copied ? "已复制" : "复制全部")
            }
            .font(Typography.body)
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .background(Palette.accentFill)
            .clipShape(Capsule())
            .opacity(model.entries.isEmpty ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .disabled(model.entries.isEmpty)
        .accessibilityIdentifier("diagnostics.copy")
    }

    private var entriesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("最近记录（新的在上）")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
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
