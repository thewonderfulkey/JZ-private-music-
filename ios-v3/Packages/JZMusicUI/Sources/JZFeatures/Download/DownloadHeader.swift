import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页头图卡片（T50 平滑收缩）：「我的下载」+ 已完成摘要（T49 重排：80 渐变头图放进 surface 卡片，
/// 播放全部/随机移到下方操作行，头图里不再堆两行控件）。
///
/// `collapse` 是列表滚动驱动的 0...1 连续进度（`DownloadHeaderScrollPolicy.progress`）：
/// 头图边长 80→28、圆角、标题字号（两态交叉淡变）、间距与内边距逐帧连续插值；
/// 展开文字叠放在流式紧凑行之上（不影响布局高度），到最小时并入单行摘要条（「我的下载 · 摘要」）。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    private let collapse: CGFloat

    init(model: DownloadModel, collapse: CGFloat = 0) {
        self.model = model
        self.collapse = min(max(collapse, 0), 1)
    }

    var body: some View {
        HStack(spacing: lerp(Spacing.m, Spacing.s)) {
            artwork
            textBlock
        }
        .padding(.horizontal, innerHorizontalInset)
        .padding(.vertical, verticalInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .fill(Palette.surface)
                .opacity(cardChromeOpacity)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.06 * cardChromeOpacity), lineWidth: 0.5)
        )
        .padding(.horizontal, Spacing.l)
    }

    // MARK: - 连续插值

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(from), Double(to), Double(collapse)))
    }

    private func eased(from: Double, to: Double) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.smoothstep(Double(collapse), from: from, to: to))
    }

    private var artworkSide: CGFloat {
        lerp(DownloadHeaderMetrics.artworkSide, DownloadHeaderMetrics.compactArtworkSide)
    }

    /// 卡片背景/描边在前段保持，末段随卡片缩到最小时溶进页面背景（终态即紧凑摘要条）。
    private var cardChromeOpacity: CGFloat {
        1 - eased(from: 0.62, to: 1.0)
    }

    /// 卡片内边距：展开 12（+ 外侧 16）→ 紧凑 0（仅外侧 16，对齐摘要条）。
    private var innerHorizontalInset: CGFloat {
        lerp(Spacing.m, 0)
    }

    /// 垂直内边距：展开 12 + 头图 80 = 104；紧凑 (32 - 28) / 2 + 头图 28 = 32。
    private var verticalInset: CGFloat {
        let compactInset = (DownloadHeaderMetrics.compactBarHeight - DownloadHeaderMetrics.compactArtworkSide) / 2
        return lerp(Spacing.m, compactInset)
    }

    // MARK: - 头图（共享：连续缩小；大图标缩到很小后交叉淡成紧凑小图标）

    private var artwork: some View {
        let side = artworkSide
        let swap = eased(from: 0.72, to: 1.0)
        return ZStack {
            artworkGradient(cornerRadius: lerp(Radius.card, Radius.artwork))
            Image(systemName: "arrow.down.circle.fill")
                .font(Typography.largeSymbol)
                .foregroundStyle(Color.white)
                .scaleEffect(side / DownloadHeaderMetrics.artworkSide)
                .opacity(1 - swap)
            Image(systemName: "arrow.down")
                .font(Typography.micro.weight(.bold))
                .foregroundStyle(Color.white)
                .opacity(swap)
        }
        .frame(width: side, height: side)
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

    // MARK: - 文字（紧凑单行定义布局高度；展开两行叠放并交叉淡出）

    private var textBlock: some View {
        compactLine
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(compactTextOpacity)
            .scaleEffect(0.96 + 0.04 * collapse, anchor: .leading)
            .accessibilityHidden(collapse < 0.5)
            .overlay(alignment: .leading) {
                expandedBlock
                    .fixedSize()
                    .scaleEffect(1 - 0.06 * collapse, anchor: .leading)
                    .opacity(1 - expandedTextOpacity)
                    .accessibilityHidden(collapse >= 0.5)
            }
    }

    private var compactTextOpacity: CGFloat {
        eased(from: 0.5, to: 0.95)
    }

    private var expandedTextOpacity: CGFloat {
        eased(from: 0.35, to: 0.85)
    }

    /// 两套文字（展开两行 / 紧凑单行）同时渲染做交叉淡变；正式可见性标识只给按进度激活的那一套，
    /// 另一套用带后缀的标识——否则 XCUITest/AX 会出现两个 `screen.downloads`（UI #56 实红）。
    private var activeCopyIsCompact: Bool {
        collapse >= 0.5
    }

    private var expandedBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            title(isCompact: false, exposesIdentifier: !activeCopyIsCompact)
            summaryLine(exposesIdentifiers: !activeCopyIsCompact, variant: "expanded")
        }
    }

    private var compactLine: some View {
        HStack(spacing: Spacing.xs) {
            title(isCompact: true, exposesIdentifier: activeCopyIsCompact)
            Text("·")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            summaryLine(exposesIdentifiers: activeCopyIsCompact, variant: "compact")
        }
    }

    private func title(isCompact: Bool, exposesIdentifier: Bool) -> some View {
        // `screen.downloads` 挂在可见的头图标题上（系统导航标题无法挂标识）；
        // 非激活那份改用带后缀标识，保证 AX 只有一个 `screen.downloads`。
        Text("我的下载")
            .font(isCompact ? Typography.subtitle.weight(.semibold)
                            : Typography.sectionTitle.weight(.bold))
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(exposesIdentifier
                ? "screen.downloads"
                : "screen.downloads.\(isCompact ? "compact" : "expanded")")
    }

    /// 摘要：N 首 · 时长 · 体积（已完成口径；曲数/体积标识沿用 `downloads.count`/`downloads.size`）。
    /// 展开与紧凑两态各有一份；只有激活那份暴露正式标识，另一份用 `.expanded`/`.compact` 后缀。
    private func summaryLine(exposesIdentifiers: Bool, variant: String) -> some View {
        HStack(spacing: Spacing.xs) {
            Text("\(model.completedCount) 首")
                .accessibilityIdentifier(exposesIdentifiers
                    ? "downloads.count" : "downloads.count.\(variant)")
            Text("·")
                .accessibilityHidden(true)
            if !durationText.isEmpty {
                Text(durationText)
                    .accessibilityIdentifier(exposesIdentifiers
                        ? "downloads.duration" : "downloads.duration.\(variant)")
                Text("·")
                    .accessibilityHidden(true)
            }
            Text(ByteText.text(model.completedBytes))
                .accessibilityIdentifier(exposesIdentifiers
                    ? "downloads.size" : "downloads.size.\(variant)")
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

/// 头图下方的操作行（T51）：老板要求与收藏页 `FavoritesScreen.headerButton` 一致——
/// 同款 surface 胶囊按钮、caption 字、水平 12/垂直 8 内边距；「播放全部」「随机」靠左、「定位」靠右。
/// 「多选/完成」移出此行，放到导航栏右上角与三点同一行（T51）。
struct DownloadActionBar: View {
    let onPlayAll: () -> Void
    let onShuffle: () -> Void
    let onLocate: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            capsule("播放全部", symbol: "play.fill",
                    identifier: "downloads.playAll", action: onPlayAll)
            capsule("随机", symbol: "shuffle",
                    identifier: "downloads.shuffle", action: onShuffle)
            Spacer(minLength: Spacing.s)
            capsule("定位", symbol: "location.fill",
                    identifier: "downloads.locate", action: onLocate)
        }
        .padding(.horizontal, Spacing.l)
    }

    private func capsule(_ title: String, symbol: String, identifier: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.surface)
            .clipShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }
}

/// 下载页搜索框（T49）：位于固定头部内、操作行下方、列表上方（参考收藏页）。
/// 搜索框用自定义 TextField 保留 `downloads.search` 标识（系统 `.searchable` 无法挂该标识，
/// 既有导入/下载 UI 判据按标识定位）。
struct DownloadSearchRow: View {
    @Bindable private var model: DownloadModel
    /// 搜索框焦点由下载页持有：T60 起聚焦时**保持**头图与操作条（与收藏页一致），不再折叠隐藏。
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
                // 回车提交即收起键盘（搜索框一直在固定头部，不丢焦点；头图/操作条始终保留）。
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
