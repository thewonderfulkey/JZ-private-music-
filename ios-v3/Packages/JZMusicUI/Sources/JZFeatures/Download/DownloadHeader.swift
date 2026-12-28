import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页头部：96 渐变头图（我的下载 / 摘要 / 播放全部·随机）。
/// - 搜索框已能按歌名 / 歌手 / 专辑筛选，故不再放按歌手筛选入口（2026-12-26 老板口径）；
/// - 保存位置只在设置页展示，下载页不显示路径行（同上）。
/// 由 `DownloadsScreen` 的固定头部承载（位于「下载」标题下方、定位/多选按钮行与搜索框上方；T49）。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void

    init(model: DownloadModel,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void) {
        self.model = model
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
    }

    var body: some View {
        banner
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.m)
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
                // `screen.downloads` 挂在可见的头图标题上（系统导航标题无法挂标识）。
                Text("我的下载")
                    .font(Typography.sectionTitle.weight(.bold))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen.downloads")
                summaryLine
                HStack(spacing: Spacing.s) {
                    DownloadChipButton(title: "播放全部", symbol: "play.fill",
                                       identifier: "downloads.playAll", action: onPlayAll)
                    DownloadChipButton(title: "随机", symbol: "shuffle",
                                       identifier: "downloads.shuffle", action: onShuffle)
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

/// 下载页搜索框（T49）：位于固定头部内、定位/多选按钮行下方、列表上方（参考收藏页）。
/// 搜索框用自定义 TextField 保留 `downloads.search` 标识（系统 `.searchable` 无法挂该标识，
/// 既有导入/下载 UI 判据按标识定位）。
struct DownloadSearchRow: View {
    @Bindable private var model: DownloadModel
    /// 搜索框焦点由下载页持有：聚焦时头图与按钮行折叠（搜索框保留），键盘弹起后结果不被头图挤出屏幕。
    private let focus: FocusState<Bool>.Binding

    init(model: DownloadModel, focus: FocusState<Bool>.Binding) {
        self.model = model
        self.focus = focus
    }

    var body: some View {
        searchField
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .background(Palette.background)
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
                // 回车提交即收起键盘；头图/按钮行随之恢复（搜索框一直在固定头部，不丢焦点）。
                .onSubmit { focus.wrappedValue = false }
                .accessibilityIdentifier("downloads.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

/// 下载页胶囊按钮（头图内播放全部/随机、头图下定位/多选同款；`.jzPress` 反馈）。
struct DownloadChipButton: View {
    let title: String
    let symbol: String
    let identifier: String
    let action: () -> Void

    var body: some View {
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
}

private enum DownloadHeaderMetrics {
    static let artworkSide: CGFloat = 96
    static let chipHeight: CGFloat = 34
}
