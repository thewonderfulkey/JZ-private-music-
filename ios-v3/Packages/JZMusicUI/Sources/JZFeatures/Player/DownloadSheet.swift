import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
struct DownloadSheet: View {
    private let model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            header
            content
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("下载")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.download")
            Spacer(minLength: 0)
            Button {
                model.cancelDownload()
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sheet.download.close")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.downloadPhase {
        case .idle:
            tierList
        case .preparing:
            progressStatus(FailureCopy.downloadPreparing)
        case .needsConfirm(let preparation):
            confirmView(preparation)
        case .downloading:
            downloadingView
        case .done(let file):
            doneView(file)
        case .failed(let failure):
            failedView(failure)
        }
    }

    private var tierList: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            ForEach(QualityTier.allCases, id: \.rawValue) { tier in
                Button {
                    Task { await model.requestDownload(tier) }
                } label: {
                    HStack(spacing: Spacing.s) {
                        Text(tier.displayName)
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.down.circle")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .padding(Spacing.m)
                    .background(Palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sheet.download.tier.\(tier.rawValue)")
            }
        }
    }

    private func progressStatus(_ text: String) -> some View {
        HStack(spacing: Spacing.s) {
            ProgressView()
            Text(text)
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("sheet.download.status")
        }
    }

    private func confirmView(_ preparation: DownloadPreparation) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(FailureCopy.qualityLower(requested: preparation.requestedQuality,
                                          actual: preparation.actualQuality))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.download.status")
            HStack(spacing: Spacing.m) {
                Button {
                    Task { await model.confirmDownload() }
                } label: {
                    Text(FailureCopy.downloadContinue)
                        .font(Typography.body)
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accent)
                .accessibilityIdentifier("sheet.download.confirm")
                Button {
                    model.cancelDownload()
                } label: {
                    Text(FailureCopy.downloadCancel)
                        .font(Typography.body)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("sheet.download.cancel")
            }
        }
    }

    private var downloadingView: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            progressStatus(FailureCopy.downloadInProgress)
            Button {
                model.cancelDownload()
                dismiss()
            } label: {
                Text(FailureCopy.downloadCancel)
                    .font(Typography.body)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("sheet.download.cancel")
        }
    }

    private func doneView(_ file: DownloadedFile) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("下载完成")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.download.status")
            Text("\(file.quality.displayName) · \(bytesText(file.bytes)) · \(file.fileName)")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.body)
            }
            .buttonStyle(.bordered)
        }
    }

    private func failedView(_ failure: AppFailure) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(FailureCopy.message(for: failure))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.download.status")
            tierList
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.body)
            }
            .buttonStyle(.bordered)
        }
    }

    private func bytesText(_ bytes: Int64) -> String {
        let megabytes = Double(bytes) / DownloadMetrics.bytesPerMegabyte
        return String(format: "%.1f MB", megabytes)
    }
}

private enum DownloadMetrics {
    static let bytesPerMegabyte: Double = 1_048_576
}
