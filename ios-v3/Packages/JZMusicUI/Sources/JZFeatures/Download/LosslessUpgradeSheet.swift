import SwiftUI
import JZCore
import JZDomain
import JZUI

/// T76 无损升级：进度可见、可停止；结束显示升级/保留/未升级结果。
/// 编排全在 Domain 的 `LosslessUpgradeServing`；这里只投影进度与报告，不自己判无损、不碰文件。
@MainActor
public struct LosslessUpgradeSheet: View {
    private let service: any LosslessUpgradeServing
    private let trackIDs: [TrackID]
    private let onClose: () -> Void
    @State private var progress: LosslessUpgradeProgress?
    @State private var report: LosslessUpgradeReport?
    @State private var running = true

    public init(service: any LosslessUpgradeServing, trackIDs: [TrackID],
                onClose: @escaping () -> Void) {
        self.service = service
        self.trackIDs = trackIDs
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    if let report {
                        reportSection(report)
                    } else {
                        progressSection
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.l)
            }
            .frame(maxWidth: .infinity)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("无损升级")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", action: onClose)
                        .disabled(running)
                        .accessibilityIdentifier("losslessUpgrade.close")
                }
            }
            .interactiveDismissDisabled(running)
        }
        .task { await run() }
    }

    private func run() async {
        progress = LosslessUpgradeProgress(finished: 0, total: trackIDs.count, currentTitle: "")
        let stream = await service.losslessUpgradeProgress()
        let listener = Task { @MainActor in
            for await next in stream {
                progress = next
            }
        }
        let result = await service.losslessUpgrade(trackIDs)
        report = result
        running = false
        listener.cancel()
    }

    // MARK: - 进行中

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            ProgressView(value: fraction)
                .tint(Palette.accent)
                .accessibilityIdentifier("losslessUpgrade.progress")
            HStack(spacing: Spacing.s) {
                Text(progressText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("losslessUpgrade.text")
                Spacer(minLength: Spacing.s)
                if running {
                    Button {
                        Task { await service.stopLosslessUpgrade() }
                    } label: {
                        Text("停止")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("losslessUpgrade.stop")
                }
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private var fraction: Double {
        guard let progress, progress.total > 0 else { return 0 }
        return min(1, Double(progress.finished) / Double(progress.total))
    }

    private var progressText: String {
        guard let progress else { return "准备升级…" }
        var text = "\(progress.finished) / \(progress.total)"
        if !progress.currentTitle.isEmpty {
            text += " · " + progress.currentTitle
        }
        if progress.stopped {
            text += " · 已停止"
        }
        return text
    }

    // MARK: - 结果

    private func reportSection(_ report: LosslessUpgradeReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Image(systemName: report.isSuccess ? "checkmark.circle.fill"
                                                   : "exclamationmark.triangle.fill")
                    .font(Typography.body)
                    .foregroundStyle(report.isSuccess ? Palette.accent : Palette.warning)
                    .accessibilityHidden(true)
                Text(report.summary)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("losslessUpgrade.report")
                Spacer(minLength: 0)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))

            if !report.keptNoLossless.isEmpty {
                Text("保留原文件：" + report.keptNoLossless.map(\.title).joined(separator: "、"))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                    .accessibilityIdentifier("losslessUpgrade.kept")
            }

            ForEach(report.failed, id: \.trackID) { failure in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.warning)
                        .accessibilityHidden(true)
                    Text("\(failure.title)：\(FailureCopy.message(for: failure.failure))")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.primaryText)
                        .accessibilityIdentifier("losslessUpgrade.failure")
                    Spacer(minLength: 0)
                }
                .padding(Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            }
        }
    }
}
