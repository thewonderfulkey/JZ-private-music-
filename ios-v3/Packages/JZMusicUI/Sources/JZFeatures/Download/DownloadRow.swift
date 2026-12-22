import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页行（旧版 W-10 / C9；M8-6 T4 G-7）：48×48 `TrackArtwork` 封面 + 歌名/副行
/// + 右列两行（状态点+时长 / 音质·体积）；状态行仍是独立命中区；主行是 `JZRowButton` 整行反馈。
/// - 主行是 `JZRowButton`（`downloads.row` 标识与朗读标签挂在真正 Button 上；亮带 + 0.30s 动作延迟）；
/// - 状态行（`downloads.row.status` / `downloads.row.progress` / `downloads.row.redownload`）保持在行按钮的**兄弟**位置：
///   既不被整行朗读标签吞掉，也保留既有 `downloads.*` 标识与进度/重下按钮的独立命中区；
/// - 左滑（取消/删除/重试）与长按菜单（外层 `contextMenu`）行为不变；编辑态 `downloads.row.select` 不变。
@MainActor
struct DownloadRow: View {
    private let item: DownloadItem
    private let isEditing: Bool
    private let isSelected: Bool
    private let onTap: () -> Void
    private let onCancel: () -> Void
    private let onDelete: () -> Void
    private let onRetry: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(item: DownloadItem,
         isEditing: Bool,
         isSelected: Bool,
         onTap: @escaping () -> Void,
         onCancel: @escaping () -> Void,
         onDelete: @escaping () -> Void,
         onRetry: @escaping () -> Void) {
        self.item = item
        self.isEditing = isEditing
        self.isSelected = isSelected
        self.onTap = onTap
        self.onCancel = onCancel
        self.onDelete = onDelete
        self.onRetry = onRetry
    }

    // MARK: - 调参（缺省 = 旧版实际参数）

    private var chrome: ChromeVisualTuning {
        let _ = dynamicTypeSize
        return tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            if isEditing {
                // 编辑态勾选圈也必须是命中区（旧版整行可选；裁判 R4）：44pt 命中、与主行同一 onTap（编辑态立即）。
                Button {
                    JZRowActionGate.perform(delayed: false, action: onTap)
                } label: {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(Typography.body)
                        .foregroundStyle(isSelected ? Palette.accent : Palette.secondaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("downloads.row.select")
                .accessibilityLabel(isSelected ? "已选中" : "未选中")
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                // 主行 + 状态条同属一个行壳：点主行或状态条都触发同一亮带/延迟/动作；
                // 状态条作为 footer 仍在主 Button 之外（保留 `downloads.row.status` 独立朗读/查询），
                // 但被同一亮带罩住（M8-6 真机回访修：以前状态条没亮带，反馈不覆盖整行）。
                JZRowButton(identifier: "downloads.row",
                            accessibilityLabel: rowAccessibilityLabel,
                            delaysAction: delaysRowAction,
                            footer: AnyView(statusLine),
                            footerTriggersAction: !item.needsRedownload,
                            action: onTap) {
                    rowContent
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isEditing {
                swipeActions
            }
        }
    }

    /// 旧版 0.30s 延迟只给「点歌/开页」（已完成行 → 起播并开页）；
    /// 编辑态选中、失败/重下/进行中行动作立即执行（否则连点两行/马上开菜单会慢半拍）。
    private var delaysRowAction: Bool {
        !isEditing && !item.needsRedownload && item.status == .completed
    }

    // MARK: - 主行（封面 + 标题/副行 + 时长）

    private var rowContent: some View {
        HStack(spacing: Spacing.m) {
            artwork
            titles
            Spacer(minLength: Spacing.s)
            trailing
        }
        .frame(minHeight: mainRowMinHeight)
        .contentShape(Rectangle())
    }

    /// 右列两行（旧版 W-10 对齐）：上行「状态点 + 时长」，下行「音质·体积」。
    /// 状态行（`downloads.row.status`）仍是兄弟命中区，不并入行按钮。
    private var trailing: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: Spacing.xs) {
                DownloadFileStatusDot(item: item)
                Text(durationText)
                    .font(metaFont)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(minWidth: 36, alignment: .trailing)
                    .accessibilityIdentifier("downloads.row.duration")
            }
            Text(qualityLine)
                .font(TuningFont.font(family: .system,
                                      size: chrome.rowMetaSize - 1,
                                      weight: .regular,
                                      textStyle: .caption2))
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier("downloads.row.meta")
        }
    }

    /// 音质·体积：本地导入按容器显示（旧版「本地 · 无损 FLAC · 4.7 MB」口径），
    /// 在线下载按实际/请求档位；下载中/失败用预计体积，已完成用实收体积。
    private var qualityLine: String {
        let bytes: Int64
        switch item.status {
        case .completed:
            bytes = item.progress.receivedBytes
        default:
            bytes = (item.progress.expectedBytes ?? 0) > 0
                ? (item.progress.expectedBytes ?? 0)
                : item.progress.receivedBytes
        }
        let size = bytes > 0 ? " · " + ByteText.megabytes(bytes) : ""
        if item.origin == .localFile {
            let container = (item.container ?? .unknown).fileExtension.uppercased()
            return "本地 · \(container)" + size
        }
        let quality = (item.actualQuality ?? item.requestedQuality).displayName
        return quality + size
    }

    /// 下载行总高对齐旧版约 72pt：主行 52 + 状态行约 20；主行随调参 `rowMinHeight` 联动（最小 52，保 48 封面 + 上下 2pt）。
    private var mainRowMinHeight: CGFloat {
        max(DownloadRowMetrics.artworkSide + 4,
            CGFloat(chrome.rowMinHeight) - DownloadRowMetrics.statusReserve)
    }

    /// 48×48 封面：统一走 T7 `TrackArtwork`（固定槽位 + 直读远程/本地旁车 + 缺失走 resolver/占位）。
    /// 下载记录 `coverURL` 为空时，把 `Download/Cover/<基名>.jpg` 旁车作为 fallback 交给它（旧曲库/导入旁车可直接显示）。
    private var artwork: some View {
        TrackArtwork(track: item.track,
                     side: DownloadRowMetrics.artworkSide,
                     cornerRadius: Radius.artwork,
                     fallbackURL: item.track.coverURL == nil
                        ? item.fileName.map { LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: $0) }
                        : nil,
                     identifier: "downloads.row.artwork")
            .accessibilityHidden(true)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(item.track.title)
                .font(TuningFont.font(family: .system,
                                      size: chrome.rowTitleSize,
                                      weight: .regular,
                                      textStyle: .body))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(DownloadRowMetrics.titleMinScale)
            Text(subtitle)
                .font(TuningFont.font(family: .system,
                                      size: chrome.rowSubtitleSize,
                                      weight: .regular,
                                      textStyle: .subheadline))
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
    }

    /// 副行 = 歌手 · 专辑（旧版 W-10；下载行不带平台胶囊）。
    private var subtitle: String {
        var parts = [item.track.artistLine]
        if !item.track.album.isEmpty {
            parts.append(item.track.album)
        }
        return parts.joined(separator: " · ")
    }

    private var metaFont: Font {
        TuningFont.font(family: .system,
                        size: chrome.rowMetaSize,
                        weight: .regular,
                        textStyle: .footnote)
    }

    private var durationText: String {
        let duration = item.track.duration
        guard duration > 0 else { return "--:--" }
        let total = Int(duration.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    /// 行朗读标签：标题 + 歌手 + 右列信息（时长与音质·体积现在画在主行按钮内部，
    /// 按钮对外是一个整体朗读元素；把右列一并念出来，图标/行内文本不丢信息）。状态行仍单独朗读。
    private var rowAccessibilityLabel: String {
        "\(item.track.title) \(item.track.artistLine) \(durationText) \(qualityLine)"
    }

    // MARK: - 状态区（进度 / 质量与体积 / 文件丢失 / 重新下载）

    private var statusLine: some View {
        HStack(spacing: Spacing.s) {
            Text(statusText)
                .font(metaFont)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier("downloads.row.status")
            if item.status == .downloading {
                ProgressView(value: item.progress.fraction)
                    .tint(Palette.accent)
                    .accessibilityIdentifier("downloads.row.progress")
            }
            if item.needsRedownload {
                Button(FailureCopy.downloadRedownload) {
                    onRetry()
                }
                .font(metaFont)
                .buttonStyle(.jzPress)
                .foregroundStyle(Palette.accent)
                .accessibilityIdentifier("downloads.row.redownload")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 左滑

    @ViewBuilder
    private var swipeActions: some View {
        switch item.status {
        case .queued, .resolving, .awaitingConfirmation, .downloading, .verifying:
            // 左滑按钮必须显式 `.automatic`：根层 `.buttonStyle(.jzPress)` 会传进 swipeActions，
            // 自定义样式会让系统左滑按钮不呈现/不可点（旧版 DownloadsTabView 也逐个写 `.automatic`）。
            Button(role: .destructive) {
                onCancel()
            } label: {
                Text(FailureCopy.downloadCancel)
            }
            .buttonStyle(.automatic) // gate-g33-ok 左滑系统按钮必须 .automatic，否则系统左滑不渲染（旧版同款）
            .accessibilityIdentifier("downloads.row.cancel")
        case .completed:
            Button(role: .destructive) {
                onDelete()
            } label: {
                Text(FailureCopy.downloadDelete)
            }
            .buttonStyle(.automatic) // gate-g33-ok 左滑系统按钮必须 .automatic，否则系统左滑不渲染（旧版同款）
            .accessibilityIdentifier("downloads.row.delete")
        case .failed:
            Button {
                onRetry()
            } label: {
                Text(FailureCopy.downloadRetry)
            }
            .buttonStyle(.automatic) // gate-g33-ok 左滑系统按钮必须 .automatic，否则系统左滑不渲染（旧版同款）
            .accessibilityIdentifier("downloads.row.retry")
        case .cancelled:
            EmptyView()
        }
    }

    private var statusText: String {
        switch item.status {
        case .queued:
            return FailureCopy.downloadQueued
        case .resolving:
            return FailureCopy.downloadPreparing
        case .awaitingConfirmation:
            return FailureCopy.qualityLower(requested: item.requestedQuality,
                                            actual: item.actualQuality ?? item.requestedQuality)
        case .downloading:
            return FailureCopy.downloadInProgress + " " + percentText
        case .verifying:
            return FailureCopy.downloadVerifying
        case .completed:
            if item.fileMissing {
                return FailureCopy.downloadFileMissing
            }
            // 旧版右列两行：音质·体积已挪到 `qualityLine`；状态行只留「下载完成」，不再拼 `下载完成 · …`。
            return FailureCopy.downloadDone
        case .failed:
            return item.failure.map(FailureCopy.message(for:)) ?? FailureCopy.failed
        case .cancelled:
            return FailureCopy.downloadCancel
        }
    }

    private var percentText: String {
        let fraction = item.progress.fraction
        guard fraction > 0 else { return "" }
        let percent = Int((fraction * 100).rounded())
        return "\(percent)%"
    }
}

private enum DownloadRowMetrics {
    static let artworkSide: CGFloat = 48
    static let titleMinScale: CGFloat = 0.85
    /// 状态行（13pt 行 + 行距 4）占位：主行 = 行高 72 − 20 = 52，总高对齐旧版约 72–74pt。
    static let statusReserve: CGFloat = 20
}
