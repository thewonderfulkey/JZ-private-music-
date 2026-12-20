import SwiftUI
import JZCore
import JZUI

/// 下载行文件状态圆点（U56；旧版 `DownloadsTabView.FileStateDot` 同尺寸 6pt）。
///
/// 旧版 5 态来自 `SongFileState`（v3 `DownloadItem` 没有这个字段）；这里只从条目现有真值投影，
/// 不新增状态源、不落盘；旁车/可读性沿用既有真值（`Writeback.sidecarOnlyContainers` / `fileFacts.unreadable`）：
/// - 危险红：已完成但文件丢失（`fileMissing`，可重新下载）；
/// - 警告橙：失败 / 待确认（`failure` / 低档确认）；
/// - 次要灰：排队 / 已取消 / 已完成但只写旁车容器或文件标签不可读；
/// - 主色：已完成且文件可用，或正在解析 / 下载 / 校验。
///
/// 纯视觉：状态文案由下方 `downloads.row.status` 朗读，圆点不重复进无障碍树。
@MainActor
struct DownloadFileStatusDot: View {
    let item: DownloadItem

    var body: some View {
        Circle()
            .fill(tint)
            .frame(width: DownloadFileStatusDotMetrics.side,
                   height: DownloadFileStatusDotMetrics.side)
            .accessibilityHidden(true)
    }

    private var tint: Color {
        switch item.status {
        case .completed:
            if item.fileMissing { return Palette.danger }
            if isSidecarOnlyOrUnreadable { return Palette.secondaryText }
            return Palette.accent
        case .failed, .awaitingConfirmation:
            return Palette.warning
        case .queued, .cancelled:
            return Palette.secondaryText
        case .resolving, .downloading, .verifying:
            return Palette.accent
        }
    }

    private var isSidecarOnlyOrUnreadable: Bool {
        if item.fileFacts?.unreadable == true { return true }
        guard let container = item.container else { return false }
        return LocalLibraryPolicies.Writeback.sidecarOnlyContainers.contains(container)
    }
}

private enum DownloadFileStatusDotMetrics {
    static let side: CGFloat = 6
}
