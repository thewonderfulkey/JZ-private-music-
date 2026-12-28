import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页头图卡片：「我的下载」+ 已完成摘要（T49 重排：80 渐变头图放进 surface 卡片，
/// 播放全部/随机移到下方统一操作条，头图里不再堆两行控件）。
/// `compact`：列表向下滚动后头部自动收缩为单行摘要条（仍显示我的下载/首数/时长/体积与全部操作按钮）。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    private let compact: Bool

    init(model: DownloadModel, compact: Bool = false) {
        self.model = model
        self.compact = compact
    }

    var body: some View {
        if compact {
            compactBar
        } else {
            card
        }
    }

    private var card: some View {
        HStack(spacing: Spacing.m) {
            artwork
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title(compact: false)
                summaryLine
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .background(
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .fill(Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.06), lineWidth: 0.5)
        )
        .padding(.horizontal, Spacing.l)
    }

    private var compactBar: some View {
        HStack(spacing: Spacing.s) {
            compactArtwork
            title(compact: true)
            Text("·")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            summaryLine
            Spacer(minLength: 0)
        }
        .frame(minHeight: DownloadHeaderMetrics.compactBarHeight)
        .padding(.horizontal, Spacing.l)
        .background(Palette.background)
    }

    private func title(compact: Bool) -> some View {
        // `screen.downloads` 挂在可见的头图标题上（系统导航标题无法挂标识）。
        Text("我的下载")
            .font(compact ? Typography.subtitle.weight(.semibold)
                          : Typography.sectionTitle.weight(.bold))
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("screen.downloads")
    }

    private var artwork: some View {
        ZStack {
            artworkGradient(cornerRadius: Radius.card)
            Image(systemName: "arrow.down.circle.fill")
                .font(Typography.largeSymbol)
                .foregroundStyle(Color.white)
        }
        .frame(width: DownloadHeaderMetrics.artworkSide,
               height: DownloadHeaderMetrics.artworkSide)
        .accessibilityHidden(true)
    }

    private var compactArtwork: some View {
        ZStack {
            artworkGradient(cornerRadius: Radius.artwork)
            Image(systemName: "arrow.down")
                .font(Typography.micro.weight(.bold))
                .foregroundStyle(Color.white)
        }
        .frame(width: DownloadHeaderMetrics.compactArtworkSide,
               height: DownloadHeaderMetrics.compactArtworkSide)
        .accessibilityHidden(true)
    }

    private func artworkGradient(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(colors: [Palette.accent.opacity(0.85),
                                        Palette.accent.opacity(0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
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
            Text(ByteText.text(model.completedBytes))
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
}

/// 头图下方的统一操作条（T49 重排，参考收藏页按钮行）：四个等宽动作同一容器、同一 44pt 命中高度，
/// 播放全部为强调色；定位/多选不再孤立悬浮在右侧。编辑态「多选」变「完成」并高亮。
struct DownloadActionBar: View {
    let isEditing: Bool
    let onPlayAll: () -> Void
    let onShuffle: () -> Void
    let onLocate: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            action(title: "播放全部", symbol: "play.fill",
                   identifier: "downloads.playAll", emphasized: true, handler: onPlayAll)
            divider
            action(title: "随机", symbol: "shuffle",
                   identifier: "downloads.shuffle", handler: onShuffle)
            divider
            action(title: "定位", symbol: "location.fill",
                   identifier: "downloads.locate", handler: onLocate)
            divider
            action(title: isEditing ? "完成" : "多选",
                   symbol: isEditing ? "checkmark" : "checklist",
                   identifier: "downloads.edit", emphasized: isEditing, handler: onEdit)
        }
        .frame(height: DownloadHeaderMetrics.actionBarHeight)
        .background(
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .fill(Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.06), lineWidth: 0.5)
        )
        .padding(.horizontal, Spacing.l)
    }

    private var divider: some View {
        Rectangle()
            .fill(Palette.primaryText.opacity(0.08))
            .frame(width: 0.5, height: 20)
            .accessibilityHidden(true)
    }

    private func action(title: String, symbol: String, identifier: String,
                        emphasized: Bool = false,
                        handler: @escaping () -> Void) -> some View {
        Button(action: handler) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .font(Typography.caption.weight(.semibold))
            .foregroundStyle(emphasized ? Palette.accent : Palette.primaryText)
            .frame(maxWidth: .infinity, minHeight: DownloadHeaderMetrics.actionBarHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }
}

/// 下载页搜索框（T49）：位于固定头部内、操作条下方、列表上方（参考收藏页）。
/// 搜索框用自定义 TextField 保留 `downloads.search` 标识（系统 `.searchable` 无法挂该标识，
/// 既有导入/下载 UI 判据按标识定位）。
struct DownloadSearchRow: View {
    @Bindable private var model: DownloadModel
    /// 搜索框焦点由下载页持有：聚焦时头图与操作条折叠（搜索框保留），键盘弹起后结果不被头图挤出屏幕。
    private let focus: FocusState<Bool>.Binding

    init(model: DownloadModel, focus: FocusState<Bool>.Binding) {
        self.model = model
        self.focus = focus
    }

    var body: some View {
        searchField
            .padding(.horizontal, Spacing.l)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
            TextField("搜歌名、歌手、专辑", text: $model.query)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused(focus)
                .submitLabel(.search)
                // 回车提交即收起键盘；头图/操作条随之恢复（搜索框一直在固定头部，不丢焦点）。
                .onSubmit { focus.wrappedValue = false }
                .accessibilityIdentifier("downloads.search")
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: DownloadHeaderMetrics.actionBarHeight)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.row)
                .strokeBorder(Palette.primaryText.opacity(0.06), lineWidth: 0.5)
        )
    }
}

private enum DownloadHeaderMetrics {
    static let artworkSide: CGFloat = 80
    static let compactArtworkSide: CGFloat = 28
    static let compactBarHeight: CGFloat = 32
    static let actionBarHeight: CGFloat = 44
}
