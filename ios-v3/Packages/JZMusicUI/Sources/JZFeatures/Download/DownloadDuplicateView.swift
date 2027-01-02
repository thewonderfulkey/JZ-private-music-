import SwiftUI
import JZCore
import JZDomain
import JZUI

/// T130：下载面板的「已存在」确认（完整词条 + 三动作）。
/// 只读 `DownloadDuplicatePrompt`（匹配与词条投影在 JZDomain），不自己判同一录音、不比较歌名/歌手（G18）。
@MainActor
struct DownloadDuplicatePromptView: View {
    private let prompt: DownloadDuplicatePrompt
    private let model: DownloadModel

    init(prompt: DownloadDuplicatePrompt, model: DownloadModel) {
        self.prompt = prompt
        self.model = model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("本地已有《\(prompt.details.title)》")
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.download.duplicate.title")
                Text("下载库里已存在同一录音，是否还要下载？")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("sheet.download.duplicate.question")
            }
            entryCard
            if prompt.matchCount > 1 {
                Text("下载库里已有 \(prompt.matchCount) 份同一录音，覆盖会把它们都删掉后再下。")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("sheet.download.duplicate.count")
            }
            actionButtons
        }
    }

    /// 已存在词条卡片：封面复用 `TrackArtwork`（缺失走占位/旁车），信息有哪项显示哪项。
    private var entryCard: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            TrackArtwork(track: prompt.existing.track,
                         side: DownloadDuplicateMetrics.coverSide,
                         cornerRadius: Radius.artwork,
                         fallbackURL: prompt.details.coverFallbackURL,
                         identifier: "sheet.download.duplicate.cover")
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("已存在")
                    .font(Typography.micro.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, Spacing.s)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Palette.accent.opacity(0.14)))
                    .accessibilityIdentifier("sheet.download.duplicate.exists")
                Text(prompt.details.title)
                    .font(Typography.songTitle.weight(.medium))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier("sheet.download.duplicate.name")
                Text(prompt.details.artistLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sheet.download.duplicate.artist")
                if let album = prompt.details.album {
                    Text(album)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("sheet.download.duplicate.album")
                }
                if let meta = metaText {
                    Text(meta)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("sheet.download.duplicate.meta")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.download.duplicate.entry")
    }

    private var metaText: String? {
        let parts = [prompt.details.duration, prompt.details.quality, prompt.details.size]
            .compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var actionButtons: some View {
        VStack(spacing: Spacing.s) {
            Button {
                Task { await model.resolveDuplicate(.keepBoth) }
            } label: {
                Text("仍然下载（两份并存）")
                    .frame(maxWidth: .infinity, minHeight: DownloadDuplicateMetrics.buttonMinHeight)
            }
            .jzPrimaryButton()
            .accessibilityIdentifier("sheet.download.duplicate.keepBoth")

            Button {
                Task { await model.resolveDuplicate(.replace) }
            } label: {
                Text("覆盖本地（删旧再下）")
                    .frame(maxWidth: .infinity, minHeight: DownloadDuplicateMetrics.buttonMinHeight)
            }
            .jzDangerButton()
            .accessibilityIdentifier("sheet.download.duplicate.replace")

            Button {
                Task { await model.resolveDuplicate(.cancel) }
            } label: {
                Text(FailureCopy.downloadCancel)
                    .frame(maxWidth: .infinity, minHeight: DownloadDuplicateMetrics.buttonMinHeight)
            }
            .jzSecondaryButton()
            .accessibilityIdentifier("sheet.download.duplicate.cancel")
        }
    }
}

private enum DownloadDuplicateMetrics {
    /// T130：已存在词条封面边长与三个动作按钮最小命中高度（≥44pt）。
    static let coverSide: CGFloat = 64
    static let buttonMinHeight: CGFloat = 44
}
