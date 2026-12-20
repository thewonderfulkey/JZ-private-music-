import Foundation
import SwiftUI
import JZCore
import JZUI

/// 下载页行（旧版 W-10 / C9）：48×48 封面 + 歌名/副行 + 时长 + 下载状态区；行最小高走调参 `rowMinHeight`（默认 72）。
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
                .buttonStyle(.plain)
                .accessibilityIdentifier("downloads.row.select")
                .accessibilityLabel(isSelected ? "已选中" : "未选中")
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                JZRowButton(identifier: "downloads.row",
                            accessibilityLabel: rowAccessibilityLabel,
                            delaysAction: delaysRowAction,
                            action: onTap) {
                    rowContent
                }
                statusLine
                    // 状态条也是命中区（旧版整行可点；裁判 R4）：与主行同一 onTap/延迟/全局取消；
                    // 文件丢失行的「重新下载」是独立按钮，状态文字不再抢它的点击。
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !item.needsRedownload else { return }
                        JZRowActionGate.perform(delayed: delaysRowAction, action: onTap)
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

    /// 下载行总高对齐旧版约 72pt：主行 52 + 状态行约 20；主行随调参 `rowMinHeight` 联动（最小 52，保 48 封面 + 上下 2pt）。
    private var mainRowMinHeight: CGFloat {
        max(DownloadRowMetrics.artworkSide + 4,
            CGFloat(chrome.rowMinHeight) - DownloadRowMetrics.statusReserve)
    }

    /// 48×48 封面（旧版 W-10；无 URL 由 `RemoteImage` 显示占位）。圆角走 `Radius.artwork`（8）。
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                .fill(Palette.surface)
            RemoteImage(urlString: item.track.coverURL, contentMode: .fill)
        }
        .frame(width: DownloadRowMetrics.artworkSide,
               height: DownloadRowMetrics.artworkSide)
        .clipShape(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous))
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

    /// 时长 + 文件状态点（U56；旧版右侧「状态点 + 时长」两行中的上行；质量/体积仍在状态行）。
    private var trailing: some View {
        HStack(spacing: Spacing.xs) {
            DownloadFileStatusDot(item: item)
            Text(durationText)
                .font(metaFont)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
                .lineLimit(1)
        }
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

    /// 行朗读标签：与既有 `SongRow` 口径一致（标题 + 歌手）；状态行是兄弟元素，不并入。
    private var rowAccessibilityLabel: String {
        "\(item.track.title) \(item.track.artistLine)"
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
                .buttonStyle(.plain)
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
            .buttonStyle(.automatic)
            .accessibilityIdentifier("downloads.row.cancel")
        case .completed:
            Button(role: .destructive) {
                onDelete()
            } label: {
                Text(FailureCopy.downloadDelete)
            }
            .buttonStyle(.automatic)
            .accessibilityIdentifier("downloads.row.delete")
        case .failed:
            Button {
                onRetry()
            } label: {
                Text(FailureCopy.downloadRetry)
            }
            .buttonStyle(.automatic)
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
            let quality = (item.actualQuality ?? item.requestedQuality).displayName
            let bytes = ByteText.megabytes(item.progress.receivedBytes)
            return FailureCopy.downloadDone + " · " + quality + " · " + bytes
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

/// 下载页固定 header（U55）：大标题「下载」+ 96 渐变头图（我的下载 / 摘要 / 播放全部·随机）
/// + 保存位置与路径 + 编辑 + 歌手胶囊条 + 未解决 + 本页搜索。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 搜索框聚焦（键盘弹起）时收起标题/头图/路径行：U55 的 96 头图 + 路径 + 歌手条 + 搜索行约 380pt，
    /// 加上键盘后列表会被挤到 0 高（probe run5/run94：搜 yest 后看不到 Yesterday）。收起大块、保留搜索/歌手/未解决,
    /// 列表在键盘上方仍有可见结果区。搜索框不在条件里（G07），焦点不会因收起而丢。
    @FocusState private var searchFocused: Bool
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onUnresolved: () -> Void
    private let onSaveLocation: () -> Void

    init(model: DownloadModel,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onUnresolved: @escaping () -> Void,
         onSaveLocation: @escaping () -> Void) {
        self.model = model
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onUnresolved = onUnresolved
        self.onSaveLocation = onSaveLocation
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            topBlock
            artistBar
            footerRow
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    /// 标题 + 96 渐变大卡 + 保存位置/编辑（搜索聚焦时高度收到 0；整块留在视图树里，搜索框身份不变）。
    private var topBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title
            banner
            locationRow
        }
        .frame(height: searchFocused ? CGFloat(0) : nil, alignment: .top)
        .clipped()
        .opacity(searchFocused ? 0 : 1)
        .accessibilityHidden(searchFocused)
    }

    private var title: some View {
        Text("下载")
            .font(Typography.pageTitle)
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityIdentifier("screen.downloads")
    }

    private var banner: some View {
        HStack(spacing: Spacing.m) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Palette.accent.opacity(0.85),
                                                Palette.accent.opacity(0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                Image(systemName: "arrow.down.circle.fill")
                    .font(Typography.largeSymbol)
                    .foregroundStyle(Color.white)
            }
            .frame(width: DownloadHeaderMetrics.artworkSide,
                   height: DownloadHeaderMetrics.artworkSide)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("我的下载")
                    .font(Typography.sectionTitle.weight(.bold))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("downloads.banner.title")
                summaryLine
                HStack(spacing: Spacing.s) {
                    chip("播放全部", symbol: "play.fill", identifier: "downloads.playAll",
                         action: onPlayAll)
                    chip("随机", symbol: "shuffle", identifier: "downloads.shuffle",
                         action: onShuffle)
                }
                .padding(.top, Spacing.xs)
            }
            Spacer(minLength: 0)
        }
    }

    /// 摘要：N 首 · 时长 · 体积（已完成口径；曲数/体积标识沿用 `downloads.count`/`downloads.size`）。
    private var summaryLine: some View {
        HStack(spacing: Spacing.xs) {
            Text("\(model.completedCount) 首")
                .accessibilityIdentifier("downloads.count")
            Text("·")
                .accessibilityHidden(true)
            if !durationText.isEmpty {
                Text(durationText)
                    .accessibilityIdentifier("downloads.duration")
                Text("·")
                    .accessibilityHidden(true)
            }
            Text(ByteText.megabytes(model.completedBytes))
                .accessibilityIdentifier("downloads.size")
        }
        .font(Typography.caption)
        .foregroundStyle(Palette.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private var durationText: String {
        DownloadListQuery.durationText(model.completedSeconds)
    }

    private var locationRow: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onSaveLocation) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "folder")
                    Text(model.saveLocation?.displayName ?? "").lineLimit(1)
                    Image(systemName: "chevron.right")
                }
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.saveLocation")

            Text(model.saveLocation?.path ?? "")
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier("downloads.path")

            Spacer(minLength: Spacing.s)

            Button {
                model.isEditing.toggle()
                model.selection.removeAll()
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: model.isEditing ? "checkmark" : "checklist")
                    Text(model.isEditing ? "完成" : "编辑")
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: DownloadHeaderMetrics.chipHeight)
                .background(Palette.surface)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.edit")
        }
    }

    /// 歌手胶囊条（旧版同款）：「全部」+「全部歌手」菜单 + 每位歌手胶囊；横向滑动。
    private var artistBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                artistChip(name: nil, title: "全部")
                artistMenu
                ForEach(model.artists, id: \.self) { name in
                    artistChip(name: name, title: name)
                }
            }
        }
    }

    private func artistChip(name: String?, title: String) -> some View {
        let active = model.selectedArtist == name
        return Button {
            model.selectedArtist = name
        } label: {
            Text(title)
                .font(Typography.caption.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? Palette.onAccent : Palette.primaryText)
                .lineLimit(1)
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: DownloadHeaderMetrics.chipHeight)
                .background(Capsule().fill(active ? Palette.accentFill : Palette.surface))
                .overlay(
                    Capsule().strokeBorder(active ? Color.clear
                                                  : Palette.primaryText.opacity(0.10),
                                           lineWidth: 0.5)
                )
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(name ?? "全部歌手")
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .accessibilityIdentifier(name.map { "downloads.artistChip.\($0)" }
                                 ?? "downloads.artistChip.all")
        .animation(reduceMotion ? nil : .spring(response: MotionPolicies.chipSelectResponse,
                                                      dampingFraction: MotionPolicies.chipSelectDamping),
                       value: active)
    }

    private var artistMenu: some View {
        Menu {
            Button("全部歌手") {
                model.selectedArtist = nil
            }
            .accessibilityIdentifier("downloads.artist.all")
            ForEach(model.artists, id: \.self) { name in
                Button(name) {
                    model.selectedArtist = name
                }
                .accessibilityIdentifier("downloads.artist.\(name)")
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(model.selectedArtist ?? "全部歌手").lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(Typography.micro)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: DownloadHeaderMetrics.chipHeight)
            .background(Palette.surface)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
        }
        .accessibilityIdentifier("downloads.artistFilter")
    }

    private var footerRow: some View {
        HStack(spacing: Spacing.s) {
            searchField
            chip(unresolvedTitle, symbol: "exclamationmark.bubble",
                 identifier: "downloads.unresolved", action: onUnresolved)
        }
    }

    private func chip(_ title: String, symbol: String, identifier: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
                    .lineLimit(1)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: DownloadHeaderMetrics.chipHeight)
            .background(Palette.surface)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }

    private var unresolvedTitle: String {
        let title = FailureCopy.downloadUnresolved
        guard model.unresolvedCount > 0 else { return title }
        return title + " " + String(model.unresolvedCount)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
            TextField("搜歌名、歌手、专辑", text: $model.query)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searchFocused)
                .accessibilityIdentifier("downloads.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

private enum DownloadHeaderMetrics {
    static let artworkSide: CGFloat = 96
    static let chipHeight: CGFloat = 34
}
