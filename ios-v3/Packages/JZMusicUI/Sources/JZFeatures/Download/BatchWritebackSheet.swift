import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 批量写回（FR-LIB-007）：进度可见、可停止；停止后已完成项保留。
///
/// 写回参数与「哪些字段写进文件」只由 Domain 组装（`LocalLibrary.writeback`），这里只投影进度与报告。
@MainActor
public struct BatchWritebackSheet: View {
    private let model: LocalLibraryModel
    private let onClose: () -> Void

    public init(model: LocalLibraryModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    if let report = model.writebackReport {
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
            .navigationTitle("批量写回")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", action: onClose)
                        .accessibilityIdentifier("batchWriteback.close")
                }
            }
        }
    }

    // MARK: - 进行中

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            ProgressView(value: fraction)
                .tint(Palette.accent)
                .accessibilityIdentifier("batchWriteback.progress")
            HStack(spacing: Spacing.s) {
                Text(progressText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("batchWriteback.text")
                Spacer(minLength: Spacing.s)
                if model.isWritingBack {
                    Button {
                        Task { await model.stopWriteback() }
                    } label: {
                        Text("停止")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("batchWriteback.stop")
                }
            }
        }
    }

    private var fraction: Double {
        guard let progress = model.writebackProgress, progress.total > 0 else { return 0 }
        return min(1, Double(progress.finished) / Double(progress.total))
    }

    private var progressText: String {
        guard let progress = model.writebackProgress else { return "准备写回…" }
        var text = "\(progress.finished) / \(progress.total)"
        if let current = progress.currentTitle, !current.isEmpty {
            text += " · " + current
        }
        if !model.isWritingBack && progress.stopped {
            text += " · 已停止"
        }
        return text
    }

    // MARK: - 结果

    private func reportSection(_ report: WritebackReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if model.writebackProgress?.stopped == true {
                Text("已停止；已完成写回的曲目保留")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("batchWriteback.stopped")
            }
            Text(report.summary)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("batchWriteback.report")
            ForEach(report.failed, id: \.trackID) { failure in
                Text(FailureCopy.message(for: failure.failure))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("batchWriteback.failure")
            }
        }
    }
}
