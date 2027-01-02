import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页行（老板 2026-12-24 拍板）：统一复用全站 `SongRow`（52 封面 / 总高 80 / 整行亮带 / 0.30s 延迟）。
/// - 已完成且文件在（非编辑态）：纯 SongRow（平台胶囊 + 时长 + 心形）；不再显示「下载完成」第三行，
///   也不显示音质·体积行；状态与音质·体积只进长按菜单（`DownloadsScreen.rowMenu`）和无障碍值；
/// - 进行中 / 失败 / 已完成但文件丢失：同一个 SongRow 壳内保留 footer（状态、进度、重试/重新下载），
///   动作立即执行（`delaysAction: false`）；
/// - 编辑态：整行仍是唯一命中目标，行首勾选圈在 SongRow 内（`downloads.row.select`），隐藏心形，
///   选择立即执行；不嵌套 Button；
/// - 左滑（取消/删除/重试）与长按菜单（外层 `contextMenu`）保留。
@MainActor
struct DownloadRow: View {
    private let item: DownloadItem
    private let isEditing: Bool
    private let isSelected: Bool
    private let isFavorite: Bool
    private let onToggleFavorite: (() -> Void)?
    private let onTap: () -> Void
    private let onCancel: () -> Void
    private let onDelete: () -> Void
    private let onEdit: (() -> Void)?
    private let onRetry: () -> Void
    /// T123：长按菜单/左滑动作只给露过脸的行挂（旧版 v2.4.53 懒挂载口径）；默认 true 保持既有调用方。
    private let showsSwipeActions: Bool

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(item: DownloadItem,
         isEditing: Bool,
         isSelected: Bool,
         isFavorite: Bool = false,
         showsSwipeActions: Bool = true,
         onToggleFavorite: (() -> Void)? = nil,
         onTap: @escaping () -> Void,
         onCancel: @escaping () -> Void,
         onDelete: @escaping () -> Void,
         onEdit: (() -> Void)? = nil,
         onRetry: @escaping () -> Void) {
        self.item = item
        self.isEditing = isEditing
        self.isSelected = isSelected
        self.isFavorite = isFavorite
        self.showsSwipeActions = showsSwipeActions
        self.onToggleFavorite = onToggleFavorite
        self.onTap = onTap
        self.onCancel = onCancel
        self.onDelete = onDelete
        self.onEdit = onEdit
        self.onRetry = onRetry
    }

    // MARK: - 调参（缺省 = 旧版实际参数）

    private var chrome: ChromeVisualTuning {
        let _ = dynamicTypeSize
        return tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    @ViewBuilder
    var body: some View {
        let row = SongRow(track: item.track,
                          identifier: "downloads.row",
                          isFavorite: showsHeart && isFavorite,
                          favoriteIdentifier: showsHeart ? "downloads.row.favorite" : nil,
                          onToggleFavorite: onToggleFavorite,
                          onTap: onTap,
                          artworkURL: artworkFallbackURL,
                          accessibilityLabel: rowAccessibilityLabel,
                          footer: showsFooter ? AnyView(statusLine) : nil,
                          footerTriggersAction: footerTriggersAction,
                          delaysAction: delaysAction,
                          selection: isEditing ? isSelected : nil,
                          accessibilityValue: rowAccessibilityValue)
        if showsSwipeActions {
            row.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !isEditing {
                    swipeActions
                }
            }
        } else {
            row
        }
    }

    // MARK: - 状态映射

    /// 已完成且文件在：行本体是纯 SongRow（没有 footer）。
    private var isCompletedAndPresent: Bool {
        item.status == .completed && !item.fileMissing
    }

    /// 已完成且文件在、非编辑态才显示心形；编辑态统一隐藏。
    private var showsHeart: Bool {
        !isEditing && isCompletedAndPresent && onToggleFavorite != nil
    }

    /// 除「已完成且文件在」外都保留 footer（进行中 / 失败 / 文件丢失 / 待确认等）。
    private var showsFooter: Bool {
        !isCompletedAndPresent
    }

    /// 只有「已完成且文件在」的普通行走 0.30s 延迟；编辑选中、失败重试、重下、进行中立即执行。
    private var delaysAction: Bool {
        !isEditing && isCompletedAndPresent
    }

    /// footer 里自带重试/重下按钮时（失败 / 文件丢失），点 footer 空白不再触发整行动作；
    /// 编辑态隐藏重试/重下按钮，整行（含 footer）都归选择，点哪里都触发同一选择动作。
    private var footerTriggersAction: Bool {
        isEditing || !(item.status == .failed || item.needsRedownload)
    }

    /// 下载记录 `coverURL` 为空时，把 `Download/Cover/<基名>.jpg` 旁车作为 fallback 交给 SongRow。
    private var artworkFallbackURL: String? {
        item.track.coverURL == nil
            ? item.fileName.map { LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: $0) }
            : nil
    }

    /// 行朗读标签保留旧口径（标题 + 歌手 + 时长）；状态/音质·体积移到 accessibilityValue。
    private var rowAccessibilityLabel: String {
        "\(item.track.title) \(item.track.artistLine) \(durationText)"
    }

    /// 已完成纯行：状态 + 音质·体积（旧版右列/状态行的朗读信息，现在只在无障碍值里）；
    /// 带 footer 的行：footer 自己朗读状态，这里补音质·体积，避免重复念状态。
    private var rowAccessibilityValue: String? {
        if isCompletedAndPresent {
            return "\(Self.displayStatus(for: item))，\(Self.displayMetadata(for: item))"
        }
        return Self.displayMetadata(for: item)
    }

    private var durationText: String {
        let duration = item.track.duration
        guard duration.isFinite, duration > 0 else { return "--:--" }
        let total = Int(duration.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private var metaFont: Font {
        TuningFont.font(family: .system,
                        size: chrome.rowMetaSize,
                        weight: .regular,
                        textStyle: .footnote)
    }

    // MARK: - 状态区（footer：状态 / 进度 / 失败重试 / 文件丢失重下）

    private var statusLine: some View {
        HStack(spacing: Spacing.s) {
            Text(Self.displayStatus(for: item))
                .font(metaFont)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier("downloads.row.status")
            if item.status == .downloading, item.progress.fraction < 1 {
                ProgressView(value: item.progress.fraction)
                    .tint(Palette.accent)
                    .accessibilityIdentifier("downloads.row.progress")
            }
            if !isEditing {
                if item.needsRedownload {
                    footerActionButton(FailureCopy.downloadRedownload)
                } else if item.status == .failed {
                    footerActionButton(FailureCopy.downloadRetry)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, CGFloat(RowLayoutPolicy.contentHorizontalInset))
        .padding(.bottom, CGFloat(RowLayoutPolicy.verticalInset))
    }

    /// footer 在主 Button 之外（`JZRowShell` 单独一层），这里放独立按钮不会嵌套命中区；
    /// 亮带罩住主行 + footer。
    private func footerActionButton(_ title: String) -> some View {
        Button(title) {
            onRetry()
        }
        .font(metaFont)
        .buttonStyle(.jzPress)
        .foregroundStyle(Palette.accent)
        .accessibilityIdentifier("downloads.row.redownload")
    }

    // MARK: - 展示文案（长按菜单与无障碍值共用；不在视图里写第二份公式）

    /// 状态文案唯一出口（长按菜单信息行与 footer 共用）。
    static func displayStatus(for item: DownloadItem) -> String {
        switch item.status {
        case .queued:
            return FailureCopy.downloadQueued
        case .resolving:
            return FailureCopy.downloadPreparing
        case .awaitingConfirmation:
            return FailureCopy.qualityLower(requested: item.requestedQuality,
                                            actual: item.actualQuality ?? item.requestedQuality)
        case .downloading:
            return FailureCopy.downloadInProgress + " " + percentText(for: item)
        case .verifying:
            return FailureCopy.downloadVerifying
        case .completed:
            return item.fileMissing ? FailureCopy.downloadFileMissing : FailureCopy.downloadDone
        case .failed:
            return item.failure.map(FailureCopy.message(for:)) ?? FailureCopy.failed
        case .cancelled:
            return FailureCopy.downloadCancel
        }
    }

    /// 音质·体积唯一出口（长按菜单与无障碍值共用）：本地导入按容器显示（旧版「本地 · 无损 FLAC · 4.7 MB」口径），
    /// 在线下载按实际/请求档位；下载中/失败用预计体积，已完成用实收体积。
    static func displayMetadata(for item: DownloadItem) -> String {
        let bytes: Int64
        switch item.status {
        case .completed:
            bytes = item.progress.receivedBytes
        default:
            bytes = (item.progress.expectedBytes ?? 0) > 0
                ? (item.progress.expectedBytes ?? 0)
                : item.progress.receivedBytes
        }
        let size = bytes > 0 ? " · " + ByteText.text(bytes) : ""
        if item.origin == .localFile {
            let container = (item.container ?? .unknown).fileExtension.uppercased()
            return "本地 · \(container)" + size
        }
        let quality = (item.actualQuality ?? item.requestedQuality).displayName
        return quality + size
    }

    private static func percentText(for item: DownloadItem) -> String {
        let fraction = item.progress.fraction
        guard fraction > 0 else { return "" }
        let percent = Int((fraction * 100).rounded())
        return "\(percent)%"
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
            // 旧版 `DownloadRowSwipe.trailingOrder = [.delete, .edit]`：delete 声明在前 =
            // 最贴右边缘，edit 在它左边。edit 仅已完成行出现。
            Button(role: .destructive) {
                onDelete()
            } label: {
                Text(FailureCopy.downloadDelete)
            }
            .buttonStyle(.automatic) // gate-g33-ok 左滑系统按钮必须 .automatic，否则系统左滑不渲染（旧版同款）
            .accessibilityIdentifier("downloads.row.delete")
            if let onEdit {
                Button(action: onEdit) {
                    Label("歌曲信息", systemImage: "pencil")
                }
                .buttonStyle(.automatic) // gate-g33-ok 左滑系统按钮必须 .automatic，否则系统左滑不渲染（旧版同款）
                .tint(Palette.secondaryText)
                .accessibilityIdentifier("downloads.row.edit")
            }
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
}
